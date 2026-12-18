-- Lua language server from sumneko/lua-language-server.
-- Formatting is stylua's job; this only turns on hints and the standard
-- library the repo's Lua targets (LuaJIT, nvim's runtime).
---@type minimal.lsp.config
return {
  filetypes = { 'lua' },
  cmd = { 'lua-language-server' },
  root_markers = {
    '.luarc.json',
    '.luarc.jsonc',
  },
  settings = {
    Lua = {
      hint = { enable = true },
      format = { enable = false }, -- use stylua for formatting
    },
  },
}
