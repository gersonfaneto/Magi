local tabline = require('minimal.plugin.tabline')

describe('[plugin][tabline]', function()
  local root ---@type string
  local old_cwd ---@type string
  local old_has_nf ---@type boolean?
  local old_devicons ---@type table?

  ---Write a file creating parent directories as needed
  ---@param relpath string
  ---@return string
  local function write_file(relpath)
    local path = vim.fs.joinpath(root, relpath)
    vim.fn.mkdir(vim.fs.dirname(path), 'p')
    vim.fn.writefile({ 'line' }, path)
    return path
  end

  before_each(function()
    old_cwd = vim.fn.getcwd()
    old_has_nf = vim.g.has_nf
    old_devicons = package.loaded['nvim-web-devicons']
    root = vim.fn.tempname()
    vim.fn.mkdir(root, 'p')
    vim.cmd('silent! tabonly!')
    vim.cmd('silent! only!')
    vim.cmd('silent! enew!')
    vim.t._tabname = nil
    vim.cmd.cd(root)
    tabline.setup()
  end)

  after_each(function()
    vim.g.has_nf = old_has_nf
    package.loaded['nvim-web-devicons'] = old_devicons
    tabline.setup()
    vim.cmd('silent! tabonly!')
    vim.cmd('silent! only!')
    vim.cmd('silent! enew!')
    vim.t._tabname = nil
    vim.cmd.cd(old_cwd)
    vim.fn.delete(root, 'rf')
  end)

  it('applies naming and padding options to rendered tabs', function()
    write_file('src/main.lua')
    vim.cmd.edit('src/main.lua')

    tabline.setup({
      strip_extension = false,
      parent_dir = false,
      padding = { left = '[', right = ']' },
    })
    local rendered = tabline()
    assert.is_truthy(rendered:find('%1T[main.lua]%X', 1, true))
  end)

  it('resets omitted options on repeated setup', function()
    write_file('src/main.lua')
    vim.cmd.edit('src/main.lua')

    tabline.setup({
      strip_extension = false,
      parent_dir = false,
      padding = { left = '[', right = ']' },
    })
    assert.are.same(false, tabline.opts.strip_extension)

    tabline.setup()
    assert.are.same(true, tabline.opts.strip_extension)
    assert.are.same(true, tabline.opts.parent_dir)
    assert.are.same({ left = ' ', right = ' ' }, tabline.opts.padding)
    local rendered = tabline()
    assert.is_truthy(rendered:find('%1T src/main %X', 1, true))
  end)

  it('highlights tab icons with their devicons group', function()
    write_file('src/main.lua')
    vim.g.has_nf = true
    package.loaded['nvim-web-devicons'] = {
      get_icon = function(name)
        if name == 'main.lua' then
          return 'L', 'DevIconLua'
        end
      end,
    }
    vim.cmd.edit('src/main.lua')

    local rendered = tabline()
    assert.is_truthy(rendered:find('%#DevIconLua#L%#TabLineSel#', 1, true))
  end)

  it('disables icons and label extras through setup', function()
    write_file('src/main.lua')
    vim.cmd.edit('src/main.lua')
    vim.cmd.split()
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'changed' })

    tabline.setup({
      icons = false,
      win_count = false,
      modified = false,
    })
    local rendered = tabline()
    assert.is_falsy(rendered:find('%#DevIconLua#', 1, true))
    assert.is_falsy(rendered:find('[2]', 1, true))
    assert.is_falsy(rendered:find(' * ', 1, true))
  end)
end)
