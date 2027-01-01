---@type minimal.pack.spec
return {
  src = 'module://minimal.plugin.tabline',
  data = {
    enabled = not vim.g.vscode,
    postload = function()
      require('minimal.plugin.tabline').setup()
    end,
  },
}
