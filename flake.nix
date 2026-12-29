# flake.nix --- the heart of my dotfiles
#
# Welcome to ground zero. Where the whole flake gets set up and all its modules
# are loaded.
{
  description = "A grossly incandescent nixos config.";

  inputs = {
    # Core dependecies
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    agenix.url = "github:ryantm/agenix";
    agenix.inputs.nixpkgs.follows = "nixpkgs";
    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";

    # Extras (imported directly by modules/hosts that need them)
    # Nightly neovim for config/nvim (vim.pack + 0.13+ APIs). Used as a
    # package, not an overlay: as an overlay it can mismatch the bundled
    # tree-sitter vendor hash when our treesitter differs from its expected.
    neovim-nightly.url = "github:nix-community/neovim-nightly-overlay";
    neovim-nightly.inputs.nixpkgs.follows = "nixpkgs";
    nixos-hardware.url = "github:nixos/nixos-hardware";
    llm-agents.url = "github:numtide/llm-agents.nix";

    # Nix linter/LSP for config/nvim (packages/_nvim-deps.nix).
    nib.url = "github:manic-systems/nib";
    nib.inputs.nixpkgs.follows = "nixpkgs";

    treefmt-nix.url = "github:numtide/treefmt-nix";
    treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";

    # Helium is not in nixpkgs...
    helium-browser.url = "github:0xc000022070/helium-browser-flake";
    helium-browser.inputs.nixpkgs.follows = "nixpkgs";

    # Vicinae keeps its own nixpkgs pin so its Cachix cache stays usable.
    vicinae.url = "github:vicinaehq/vicinae";
  };

  nixConfig = {
    extra-substituters = [
      "https://nix-community.cachix.org"
      "https://cache.numtide.com" # llm-agents
      "https://vicinae.cachix.org"
    ];
    extra-trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      "vicinae.cachix.org-1:1kDrfienkGHPYbkpNj1mWTr7Fm1+zcenzgTizIcI3oc="
    ];
  };

  outputs = inputs:
    with import ./lib {inherit (inputs.nixpkgs) lib;};
      mkFlake inputs {
        systems = ["x86_64-linux"];

        hosts = mapHosts ./hosts;
        modules.default = import ./.;

        apps.install = mkApp "${inputs.self.packages.x86_64-linux.installer}/bin/install";
        devShells.default = import ./shell.nix;
        checks = mapModules ./test import;
        overlays = mapModules ./overlays import;
        packages = mapModules ./packages import;
        templates = import ./templates;
        treefmt = ./treefmt.nix;
      };
}
