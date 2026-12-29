## modules/editor/vim.nix
#
# (neo)vim is my go-to editor. I am a vimmer at heart, after all.
{
  self,
  lib,
  config,
  pkgs,
  ...
}:
with lib;
with self.lib; let
  cfg = config.modules.editors.vim;
  # Nightly (0.13+) for config/nvim's vim.pack + latest APIs. Taken as a
  # package, not the input's overlay, which can mismatch the bundled
  # tree-sitter vendor hash. Taken unwrapped, not run through
  # wrapNeovimUnstable: the wrapper exports VIMINIT pointing at its generated
  # init, and a set VIMINIT makes nvim skip ~/.config/nvim/init.lua entirely
  # ($MYVIMRC stays empty, only plugin//after/ dirs still load).
  neovimNightly = self.inputs."neovim-nightly".packages.neovim;
  nib = self.inputs.nib.packages.default;
  deps = pkgs.callPackage ../../packages/_nvim-deps.nix {inherit nib;};
in {
  options.modules.editors.vim = {
    enable = mkBoolOpt false;
    nerdFonts = mkOpt' types.bool false ''
      Enable nerd-font icons in nvim. Sets $NVIM_NF, which
      config/nvim/lua/minimal/core/opts.lua reads at startup (any value
      enables it; the terminal must also render a nerd font).
    '';
  };

  config = mkIf cfg.enable {
    user.packages =
      [
        neovimNightly
        pkgs.vim # fallback when nvim is unusable; config/vim/vimrc is Bekaboo/dot's .vimrc
      ]
      ++ deps.packages;

    # Symlink the whole config/nvim tree out of $XDG_CONFIG_HOME/nvim so edits
    # take effect without a rebuild. Nyx uses native vim.pack with
    # stdpath('config')/lua/... spec discovery, so a single-file init.lua shim
    # would break spec collection -- the full tree must be on stdpath.
    home.configLink."nvim" = "${config.magi.configDir}/nvim";

    # ShellCheck reads $XDG_CONFIG_HOME/shellcheckrc (or ~/.shellcheckrc); the
    # shellcheck LSP above and plain CLI use share it.
    home.configLink."shellcheckrc" = "${config.magi.configDir}/shellcheckrc";

    # Plain vim's fallback config (Bekaboo/dot's .vimrc), snapshotted into the
    # store. Interactive shells still alias vim -> nvim below.
    home.file.".vimrc".source = "${self.configDir}/vim/vimrc";

    # The ink colorscheme is rendered from the active palette into nvim's site
    # dir; it is never written into the checkout. config/nvim/colors/default.lua
    # stays as the plain fallback for a bare nvim.
    modules.theme.files.nvim = {
      input_path = "${config.magi.configDir}/theme/ink.template.lua";
      output_path = "${config.home.dataDir}/nvim/site/colors/ink.lua";
    };

    environment.shellAliases = {
      vim = "nvim";
      v = "nvim";
    };

    # config/nvim/lua/minimal/core/opts.lua gates its nerd-font icon set on
    # this being present; any value counts, so "1" is just conventional.
    #
    # qmlls (config/nvim/after/lsp/qmlls.lua) runs with `-E`, i.e. it reads
    # this variable for QML module dirs. The store binary does not infer its
    # own QML prefix, so qtdeclarative is explicit.
    environment.sessionVariables = mkMerge [
      (mkIf cfg.nerdFonts {
        NVIM_NF = "1";
      })
      {
        QML_IMPORT_PATH = deps.qmlImportPath;
      }
    ];
  };
}
