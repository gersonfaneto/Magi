---@type minimal.pack.spec
return {
  src = 'module://minimal.plugin.common_lisp',
  data = {
    cmds = { 'CommonLispStart' },
    postload = function()
      require('minimal.plugin.common_lisp').setup()
    end,
  },
}
