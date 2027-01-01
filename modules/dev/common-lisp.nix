# modules/dev/common-lisp.nix --- https://common-lisp.net/
#
# SBCL + ASDF, with Quicklisp for libraries and SLIME's Swank server for the
# Conjure REPL client in config/nvim. The Neovim side also provides Common Lisp
# tree-sitter highlighting and Lisp-aware indentation; see
# config/nvim/after/ftplugin/lisp.lua.
{
  self,
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with self.lib;
let
  devCfg = config.modules.dev;
  cfg = devCfg.common-lisp;
  slime = self.packages.cl-swank;
in {
  options.modules.dev.common-lisp = {
    enable = mkBoolOpt false;
    xdg.enable = mkBoolOpt devCfg.xdg.enable;
  };

  config = mkMerge [
    (mkIf cfg.enable {
      user.packages = with pkgs; [
        sbcl

        # Quicklisp installs its dists under $XDG_DATA_HOME at runtime; only
        # the bootstrap is packaged. Swank is read-only and comes from SLIME.
        self.packages.quicklisp
        slime
      ];
    })

    (mkIf cfg.xdg.enable {
      # SBCL's default init file is ~/.sbclrc. Point it at the live config tree,
      # which in turn loads the user-installed Quicklisp when present.
      home.configLink."sbcl/rc" = "${config.magi.configDir}/sbcl/rc";

      # ASDF reads source-registry.conf.d from $XDG_CONFIG_HOME/common-lisp.
      home.configFile = {
        "common-lisp/source-registry.conf.d/10-swank.conf".text = ''
          (:tree "${slime}/share/slime/")
        '';
        "common-lisp/source-registry.conf.d/20-local-projects.conf".text = ''
          (:tree "${config.home.dataDir}/common-lisp/source/")
        '';
      };

      environment.etc."sbclrc".text = ''
        (require :asdf)
        (setf sb-ext:*userinit-pathname-function*
              (lambda () (uiop:xdg-config-home #P"sbcl/rc")))
      '';
    })
  ];
}
