---@type minimal.pack.spec
return {
  src = 'https://github.com/Olical/conjure',
  data = {
    events = {
      event = 'FileType',
      pattern = { 'clojure', 'lisp' },
    },
    preload = function()
      vim.g['conjure#mapping#doc_word'] = { 'K' }
      -- Avoid the stock Common Lisp client's auto-connect on file load; the
      -- wrapper lets `:CommonLispStart` connect once Swank is accepting input.
      vim.g['conjure#filetype#lisp'] = 'minimal.conjure_lisp'
    end,
  },
}
