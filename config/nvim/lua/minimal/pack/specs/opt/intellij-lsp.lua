---@type minimal.pack.spec
return {
  src = 'https://github.com/JetBrains/intellij-lsp.nvim',
  data = {
    deps = {
      src = 'https://github.com/mfussenegger/nvim-dap',
      data = { optional = true },
    },
    -- Do not lazy-load on the `java`/`kotlin` filetypes: the plugin also
    -- starts from a build file when nvim is opened inside a project.
    postload = function()
      require('intellij-lsp').setup({
        -- Keep the colorscheme configured by this repo
        colorscheme = false,
        -- blink.cmp owns completion and 'completeopt', so only leave the
        -- manual `<C-x><C-o>` completion path to the plugin
        autotrigger = false,
        word_triggers = false,
        enter_accepts_completion = false,
        completeopt = false,
        -- blink.cmp shows the signature help as well
        signature_help = false,
        -- Avoid clashing with the existing `<Leader>r`, `<Leader>d`,
        -- `<Leader>t` and `<Leader>w` mappings
        keymaps = { prefix = '<Leader>j' },
      })
    end,
  },
}
