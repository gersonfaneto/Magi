-- The runtime ftplugin provides 'lisp', comments, iskeyword and commentstring.
-- Extend lispwords with ASDF and package-qualified spellings it lacks.
local extra_lispwords = {
  'defsystem',
  'defsystem*',
  'asdf:defsystem',
  'asdf:defsystem*',
  'defgeneric',
  'with-compilation-unit',
}
local lispwords = vim.opt_global.lispwords:get()
for _, word in ipairs(extra_lispwords) do
  if not vim.tbl_contains(lispwords, word) then
    vim.opt_global.lispwords:append(word)
  end
end

-- Common Lisp style uses two-space indentation with no tabs. This runs after
-- vim-sleuth, so it is a language convention rather than a detected guess.
vim.opt_local.expandtab = true
vim.opt_local.shiftwidth = 2
vim.opt_local.softtabstop = 2

vim.bo.commentstring = ';; %s'

-- nvim-treesitter names the parser `commonlisp`, while these files keep the
-- built-in `lisp` filetype. Install it once with `:TSInstall commonlisp`.
pcall(vim.treesitter.language.register, 'commonlisp', 'lisp')
