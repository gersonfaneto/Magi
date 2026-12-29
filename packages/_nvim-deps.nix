# packages/_nvim-deps.nix -- packages config/nvim expects on PATH
#
# Shared by packages/nvim.nix (the standalone `nix run`/`nix shell` wrapper)
# and modules/editors/vim.nix (Magi workstations), so the two sets can't drift.
{
  editorconfig-core-c,
  git,
  fd,
  ripgrep,
  fzf,
  gcc,
  tree-sitter,
  wl-clipboard,
  imagemagick,
  ghostscript,
  gnumake,
  cargo,
  rustc,
  nodejs,
  python3,
  luaPackages,
  stylua,
  bash-language-server,
  lua-language-server,
  efm-langserver,
  nil,
  nixd,
  alejandra,
  nixfmt,
  statix,
  deadnix,
  jq,
  marksman,
  yaml-language-server,
  ruff,
  pyright,
  gopls,
  rust-analyzer,
  clang-tools,
  shellcheck,
  shfmt,
  qt6,
  ...
}: {
  packages = [
    editorconfig-core-c

    ## Finder / core (fzf-lua hard-errors without fzf; fd/rg fall back to find/grep)
    git
    fd
    ripgrep
    fzf

    ## For nvim-treesitter (grammars compile on demand via :TSInstall)
    gcc
    tree-sitter

    ## Clipboard provider (stock pkgs.neovim's wrapper supplies this; the
    ## unwrapped nightly needs it on PATH for unnamedplus to work on Wayland)
    wl-clipboard

    ## Image previews (image.nvim's SIXEL backend; ghostscript renders PDFs)
    imagemagick
    ghostscript

    ## Plugin build toolchains (blink.cmp, LuaSnip, markdown-preview, molten)
    gnumake
    cargo
    rustc
    nodejs
    # Pynvim is used by config/nvim's Python helpers (`shlex.split()` etc.).
    (python3.withPackages (ps: [ps.pynvim]))

    ## Config lint (config/nvim/Makefile)
    luaPackages.luacheck
    stylua

    ## Language servers, linters and formatters (curated subset of
    ## config/nvim/after/lsp; the rest resolve from PATH when installed)
    bash-language-server
    lua-language-server
    efm-langserver
    nil
    nixd
    alejandra
    # nixd formats Nix with this (config/nvim/after/lsp/nixd.lua); alejandra
    # is what `nix fmt` (treefmt) uses.
    nixfmt
    statix
    deadnix
    jq # deadnix JSON -> efm via jq (also used by terraform validate)
    marksman
    yaml-language-server
    ruff
    pyright
    gopls
    rust-analyzer
    clang-tools
    shellcheck
    shfmt
    # qmlls/qmllint/qmlformat for QML (config/nvim/after/lsp/qmlls.lua).
    qt6.qtdeclarative
  ];

  # qmlls runs with `-E`, i.e. it reads QML_IMPORT_PATH. The store binary does
  # not infer its own QML prefix, so qtdeclarative is explicit.
  qmlImportPath = "${qt6.qtdeclarative}/lib/qt-6/qml";
}
