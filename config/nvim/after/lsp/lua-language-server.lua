-- Hyprland ships LuaLS stubs for its `hl` API. Magi's hyprland module links
-- them, plus a generated `magi.meta.lua`, into the live checkout's
-- config/hypr/lib; NixOS also installs the compositor's own copy under
-- share/hypr/stubs. Point LuaLS at whichever exists so hyprland.lua and its
-- modules get completions.
local function first_existing(paths)
  for _, path in ipairs(paths) do
    if vim.uv.fs_stat(path) then
      return path
    end
  end
end

local stubs = first_existing({
  (vim.env.DOTFILES_HOME or '/etc/magi') .. '/config/hypr/lib',
  '/run/current-system/sw/share/hypr/stubs',
})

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
      workspace = {
        library = stubs and { stubs } or {},
      },
    },
  },
}
