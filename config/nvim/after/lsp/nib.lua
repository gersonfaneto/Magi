-- Nix language server and linter via nib
-- https://github.com/manic-systems/nib

---@type minimal.lsp.config
return {
  cmd = { 'nib', 'lsp' },
  filetypes = { 'nix' },
  root_markers = { '.nib.toml', '.nib', 'flake.nix', 'flake.lock', '.git' },
  settings = {
    nib = {
      configuration = {
        -- `nix fmt` (treefmt) formats Nix with alejandra; nib otherwise
        -- prefers nixfmt when it is on PATH.
        format = { command = 'alejandra' },
      },
    },
  },
}
