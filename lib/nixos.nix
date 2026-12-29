# lib/nixos.nix --- syntax sugar for flakes
#
# This may look a lot like what flake-parts, flake-utils(-plus), and/or digga
# offer. I reinvent the wheel because (besides flake-utils), they are too
# volatile to depend on. They see subtle and unannounced changes, often. Since I
# rely on this flake as a basis for 100+ systems, VMs, and containers, some of
# whom are mission-critical, I'd rather have a less polished API that I fully
# control than a robust one that I cannot predict, for maximum mobility. It's
# also a more valuable learning experience.
{lib}:
with builtins;
with lib; rec {
  # nixosModulesOf :: attrs -> attrs
  nixosModulesOf = inputs: mapAttrs (_: i: i.nixosModules) (filterAttrs (_: i: i ? nixosModules) inputs);

  mkApp = program: {
    # A bare path fails 'nix flake check'; the app schema wants a string.
    program = toString program;
    type = "app";
  };

  # A flake as one system sees it: packages.${system}.foo -> packages.foo.
  forSystem = system: flake:
    flake
    // mapAttrs (_: v: v.${system} or {}) (
      filterAttrs
      (
        n: _:
          elem n [
            "packages"
            "legacyPackages"
            "devShells"
            "apps"
            "checks"
            "formatter"
          ]
      )
      flake
    );

  # The checkout's layout, rooted at DIR. `self` carries these over the store
  # snapshot; the live checkout's are the config.magi.{dir,*Dir} options in
  # modules/magi.nix, since that's the one a host may want somewhere else.
  dirsOf = dir: {
    inherit dir;
    binDir = "${dir}/bin";
    libDir = "${dir}/lib";
    configDir = "${dir}/config";
    modulesDir = "${dir}/modules";
  };

  # The `self` every module gets
  mkMagi = {
    flake,
    system,
    hostDir,
    lib,
  }:
    forSystem system flake
    // {
      inherit hostDir lib;
      inputs = mapAttrs (_: forSystem system) flake.inputs;
      modules = nixosModulesOf flake.inputs;
    };

  mkHostModules = {
    host,
    hostName,
    pkgs,
    extraModules ? [],
  }:
    [
      {
        nixpkgs.pkgs = pkgs;
        networking.hostName = mkDefault hostName;
      }
      ../.
    ]
    ++ (host.imports or [])
    ++ [
      {modules = host.modules or {};}
      (host.config or {})
      (host.hardware or {})
    ]
    ++ extraModules;

  mkFlake = {
    self,
    nixpkgs ? self.inputs.nixpkgs,
    ...
  } @ inputs: {
    apps ? {},
    checks ? {},
    devShells ? {},
    hosts ? {},
    modules ? {},
    overlays ? {},
    packages ? {},
    systems,
    treefmt ? null,
    ...
  } @ flake: let
    mkPkgs = system:
      import nixpkgs {
        inherit system;
        overlays = attrValues overlays;
        config.allowUnfree = true;
      };

    # One package set per system, not one per host. Instantiating nixpkgs is
    # expensive and every host on a system wants the identical set. The
    # fallback covers a host whose system isn't in 'systems'.
    pkgsBySystem = genAttrs systems mkPkgs;
    pkgsFor = system: pkgsBySystem.${system} or (mkPkgs system);

    # `self.{dir,*Dir}` is the store snapshot nix is evaluating; read files
    # through it (readFile, pathExists, import). `config.magi.{dir,*Dir}` is
    # the live checkout, outside the store, for paths that end up in the built
    # system (links, PATH, sourced rc files) so an edit there doesn't wait for
    # a rebuild.
    nixosConfigurations =
      mapAttrs
      (
        hostName: {
          path,
          config,
        }: let
          self' =
            mkMagi
            {
              inherit (host) system;
              lib = import ./. {
                inherit lib;
                pkgs = pkgsFor host.system;
              };
              flake = self;
              hostDir = path;
            }
            // dirsOf (toString self);
          host = config {
            inherit lib;
            self = self';
          };
        in
          nixpkgs.lib.nixosSystem {
            system = host.system;
            specialArgs.self = self';
            modules = mkHostModules {
              inherit host hostName;
              pkgs = pkgsFor host.system;
            };
          }
      )
      hosts;

    # callPackage first: the platform filter reads meta off the built
    # derivation, not off the package function.
    withPkgs = system: extraArgs: packageAttrs: let
      pkgs = pkgsFor system;
    in
      filterAttrs (_: v: !(v ? meta.platforms) || (elem system v.meta.platforms)) (
        mapAttrs (_: v: pkgs.callPackage v ({self = self.packages.${system};} // extraArgs)) packageAttrs
      );

    # Drops empty systems so 'nix flake show' won't show them
    bySystem = fn: filterAttrs (_: v: v != {}) (genAttrs systems fn);

    # treefmt-nix evaluation per system. `treefmt` is a treefmt-nix module
    # (e.g. ./treefmt.nix); the wrapper becomes `nix fmt` and the check
    # makes `nix flake check` fail on unformatted code.
    treefmtEval = system: inputs.treefmt-nix.lib.evalModule (pkgsFor system) treefmt;

    perSystem = {
      apps = bySystem (_: apps);
      # tests need this flake's inputs
      checks = bySystem (
        system:
          (withPkgs system {flake = self;} checks)
          // optionalAttrs (treefmt != null) {
            formatting = (treefmtEval system).config.build.check self;
          }
      );
      devShells = bySystem (system: withPkgs system {} devShells);
      # The standalone config/nvim wrapper needs the same 0.13+ nightly as the
      # NixOS module (vim.pack + latest APIs).
      packages = bySystem (
        system:
          withPkgs system {
            neovimNightly = self.inputs."neovim-nightly".packages.${system}.neovim;
            nib = self.inputs.nib.packages.${system}.default;
          }
          packages
      );
      formatter =
        if treefmt == null
        then {}
        else bySystem (system: (treefmtEval system).config.build.wrapper);
    };
  in
    (removeAttrs flake [
      "apps"
      "checks"
      "devShells"
      "hosts"
      "modules"
      "packages"
      "systems"
      "treefmt"
    ])
    // {
      inherit nixosConfigurations;
      nixosModules = modules;
    }
    // perSystem;
}
