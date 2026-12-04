# modules/dev/clojure.nix --- https://clojure.org/
#
# A Lisp on the JVM, with the whole Java ecosystem one interop form away.
# `deps.edn` covers most projects, Leiningen still shows up in the wild, and
# babashka is the quick-scripting escape hatch. clojure-lsp drives the editor
# support in config/nvim/after/lsp/clojure_lsp.lua.
{
  self,
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with self.lib; let
  devCfg = config.modules.dev;
  cfg = devCfg.clojure;
in {
  options.modules.dev.clojure = {
    enable = mkBoolOpt false;
    xdg.enable = mkBoolOpt devCfg.xdg.enable;
  };

  config = mkMerge [
    (mkIf cfg.enable {
      user.packages = with pkgs; [
        clojure
        leiningen
        babashka

        # Editor expectations: clojure-lsp is started by the Neovim LSP config,
        # and it shells out to clj-kondo and cljfmt for diagnostics/formatting.
        clojure-lsp
        clj-kondo
        cljfmt
        joker
      ];
    })

    (mkIf cfg.xdg.enable {
      environment.variables = {
        CLJ_CONFIG = "$XDG_CONFIG_HOME/clojure";
        CLJ_CACHE = "$XDG_CACHE_HOME/clojure";
        LEIN_HOME = "$XDG_DATA_HOME/lein";
      };
    })
  ];
}
