---@type minimal.pack.spec
return {
  src = 'https://github.com/Olical/conjure',
  data = {
    events = {
      event = 'FileType',
      pattern = 'clojure',
    },
    preload = function()
      vim.g['conjure#mapping#doc_word'] = { 'K' }
    end,
  },
}
