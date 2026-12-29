# packages/nvim.nix -- config/nvim as a standalone `nix run` / `nix shell`
#
# config/nvim is a full vim.pack tree: core/pack.lua discovers specs under
# stdpath('config')/lua/..., im/backends scans stdpath('config'), and vim.pack
# reads/writes stdpath('config')/nvim-pack-lock.json. So the wrapper gives it
# a real stdpath('config') under an isolated NVIM_APPNAME, populated with
# symlinks to the store copy except for a writable lockfile. Plugins still
# install/build on first launch via vim.pack, into the isolated data dir.
{
  lib,
  writeShellApplication,
  neovimNightly,
  nib,
  coreutils,
  callPackage,
  ...
}: let
  deps = callPackage ./_nvim-deps.nix {inherit nib;};
  config = ../config/nvim;
  appName = "nvim-magi";
  entries = builtins.attrNames (builtins.readDir config);
  links = lib.concatStringsSep "\n" (
    map (
      name: ''
        ln -sfn ${lib.escapeShellArg "${config}/${name}"} "$config_root/${name}"
      ''
    ) (lib.filter (name: name != "nvim-pack-lock.json") entries)
  );
in
  (writeShellApplication {
    name = "nvim";
    runtimeInputs = deps.packages ++ [neovimNightly coreutils];
    text = ''
      export NVIM_APPNAME=${lib.escapeShellArg appName}
      config_root="''${XDG_CONFIG_HOME:-$HOME/.config}/$NVIM_APPNAME"
      mkdir -p "$config_root"

      ${links}

      # Seed a writable lockfile from the package once; vim.pack owns it after
      # that. The store copy is read-only, so copy it instead of linking it.
      lockfile="$config_root/nvim-pack-lock.json"
      if [ ! -f "$lockfile" ]; then
        cp ${lib.escapeShellArg "${config}/nvim-pack-lock.json"} "$lockfile"
      fi
      chmod u+w "$lockfile"

      export QML_IMPORT_PATH=${lib.escapeShellArg deps.qmlImportPath}

      exec ${neovimNightly}/bin/nvim "$@"
    '';
  })
  // {
    passthru = {
      inherit config appName deps;
    };
    meta = {
      description = "Neovim nightly with my config, isolated app dir, and toolchain";
      homepage = "https://github.com/gersonfaneto/Magi";
      license = lib.licenses.mit;
      mainProgram = "nvim";
      platforms = ["x86_64-linux"];
    };
  }
