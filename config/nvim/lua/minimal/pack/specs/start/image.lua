---@type minimal.pack.spec
-- SIXEL works in foot (and through tmux); snacks.image would need the Kitty
-- graphics protocol, which foot does not speak. Oil's preview reuses this
-- setup, so the plugin is loaded at startup and only configured when the
-- terminal can actually render images. Markdown/typst popups also need their
-- treesitter parsers (`:TSInstall markdown markdown_inline`).
return {
  src = 'https://github.com/3rd/image.nvim',
  data = {
    postload = function()
      local term = vim.env.TERM or ''
      local sixel = term:match('^foot') ~= nil
        or (
          vim.env.TMUX ~= nil
          and (term:match('^tmux') or term:match('^screen'))
        )
      if not sixel then
        return
      end
      if
        vim.fn.executable('magick') == 0
        and vim.fn.executable('convert') == 0
      then
        return
      end

      require('image').setup({
        backend = 'sixel',
        processor = 'magick_cli',
        integrations = {
          markdown = {
            enabled = true,
            only_render_image_at_cursor = true,
            only_render_image_at_cursor_mode = 'popup',
          },
          asciidoc = {
            enabled = true,
            only_render_image_at_cursor = true,
            only_render_image_at_cursor_mode = 'popup',
          },
          rst = { enabled = true },
          typst = {
            enabled = true,
            only_render_image_at_cursor = true,
            only_render_image_at_cursor_mode = 'popup',
          },
        },
      })
    end,
  },
}
