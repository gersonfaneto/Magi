---@type minimal.pack.spec
return {
  src = 'https://github.com/ag-libs/lathe.nvim',
  data = {
    events = {
      event = 'FileType',
      pattern = { 'java' },
    },
    cmds = { 'LatheStart', 'LatheInit' },
    postload = function()
      require('lathe').setup()
    end,
  },
}
