# test/nixos/packages/nvim.nix --- tests for packages/nvim.nix
#
# The package is the standalone `nix run`/`nix shell` face of config/nvim.
# Pin its shape, isolated config identity, and shared runtime toolchain without
# building the (large) wrapper closure.
{
  flake,
  lib,
  system,
  ...
}:
with lib; let
  pkg = flake.packages.${system}.nvim;
  deps = pkg.passthru.deps.packages;
  names = map (p: toLower (p.pname or p.name or "")) deps;
  has = name: any (n: n == name || hasPrefix "${name}-" n) names;
in {
  testNvimPackageIsRunnable = {
    expr = {
      mainProgram = pkg.meta.mainProgram or null;
      platforms = pkg.meta.platforms or [];
      isDrv = pkg.type == "derivation";
    };
    expected = {
      mainProgram = "nvim";
      platforms = ["x86_64-linux"];
      isDrv = true;
    };
  };

  testNvimPackageUsesIsolatedConfig = {
    expr = {
      appName = pkg.passthru.appName;
      configIsNvim = hasSuffix "/config/nvim" (toString pkg.passthru.config);
      qmlPath = hasSuffix "/lib/qt-6/qml" pkg.passthru.deps.qmlImportPath;
    };
    expected = {
      appName = "nvim-magi";
      configIsNvim = true;
      qmlPath = true;
    };
  };

  testNvimPackageShipsRuntimeToolchain = {
    expr = map has [
      "git"
      "fd"
      "ripgrep"
      "fzf"
      "gcc"
      "tree-sitter"
      "gnumake"
      "cargo"
      "rustc"
      "nodejs"
      "stylua"
      "lua-language-server"
      "nixd"
    ];
    expected = map (_: true) (range 1 13);
  };
}
