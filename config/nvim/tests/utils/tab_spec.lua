local tab = require('minimal.utils.tab')

describe('[utils][tab]', function()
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
  end)

  after_each(function()
    vim.g.has_nf = old_has_nf
    package.loaded['nvim-web-devicons'] = old_devicons
    tab.configure()
    tab.set_devicons_loader(nil)
    vim.cmd('silent! tabonly!')
    vim.cmd('silent! only!')
    vim.cmd('silent! enew!')
    vim.t._tabname = nil
    vim.cmd.cd(old_cwd)
    vim.fn.delete(root, 'rf')
  end)

  it('names a single file tab as parent/filename without extension', function()
    write_file('src/main.lua')
    vim.cmd.edit('src/main.lua')
    local info = tab.info()
    assert.is_not_nil(info)
    assert.are.same('src/main', info.name)
    assert.are.same('src', info.detail)
    assert.are.same('file', info.kind)
    assert.are.same(1, info.win_count)
    assert.are.same(false, info.modified)
  end)

  it('keeps extensionless filenames intact', function()
    write_file('src/Makefile')
    vim.cmd.edit('src/Makefile')
    assert.are.same('src/Makefile', tab.info().name)
  end)

  it('strips compound extensions and keeps dotfiles intact', function()
    write_file('pkg/archive.min.lua')
    vim.cmd.edit('pkg/archive.min.lua')
    assert.are.same('pkg/archive', tab.info().name)

    write_file('src/.gitignore')
    vim.cmd.edit('src/.gitignore')
    assert.are.same('src/.gitignore', tab.info().name)
  end)

  it('uses the cwd basename for multi-window tabs', function()
    write_file('a.lua')
    write_file('b.lua')
    vim.cmd.edit('a.lua')
    vim.cmd.split('b.lua')
    local info = tab.info()
    assert.is_not_nil(info)
    assert.are.same(2, info.win_count)
    assert.are.same('directory', info.kind)
    assert.are.same(vim.fs.basename(root), info.auto)
  end)

  it('marks modified tabs', function()
    write_file('a.lua')
    vim.cmd.edit('a.lua')
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'changed' })
    assert.is_true(tab.info().modified)
  end)

  it('includes parent dirs for same-named files', function()
    write_file('src/main.lua')
    write_file('test/main.lua')
    vim.cmd.edit('src/main.lua')
    vim.cmd.tabedit('test/main.lua')

    local infos = tab.infos()
    assert.are.same('src/main', infos[1].name)
    assert.are.same('test/main', infos[2].name)
  end)

  it('numbers duplicate auto names with the same detail', function()
    write_file('main.lua')
    vim.cmd.edit('main.lua')
    vim.cmd.tabedit('main.lua')

    local base = vim.fs.basename(root) .. '/main'
    local infos = tab.infos()
    assert.are.same(base, infos[1].name)
    assert.are.same(base .. ' (2)', infos[2].name)
  end)

  it('prefers manual names and resets them to auto', function()
    write_file('src/main.lua')
    write_file('test/main.lua')
    vim.cmd.edit('src/main.lua')
    vim.cmd.tabedit('test/main.lua')

    tab.set_name(nil, 'Pinned')
    local infos = tab.infos()
    assert.are.same('src/main', infos[1].name)
    assert.are.same('Pinned', infos[2].name)

    tab.set_name(nil, '')
    infos = tab.infos()
    assert.are.same('src/main', infos[1].name)
    assert.are.same('test/main', infos[2].name)
  end)

  it('keeps auto names clear of manual names', function()
    write_file('src/main.lua')
    write_file('test/main.lua')
    vim.cmd.edit('src/main.lua')
    vim.cmd.tabedit('test/main.lua')

    tab.set_name(nil, 'src/main')
    local infos = tab.infos()
    assert.are.same('src/main (2)', infos[1].name)
    assert.are.same('src/main', infos[2].name)
  end)

  it('uses language icons from nvim-web-devicons', function()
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

    local info = tab.info()
    assert.are.same('L', info.icon)
    assert.are.same('DevIconLua', info.icon_hl)
    assert.are.same('L src/main', tab.label(info))
  end)

  it('uses the Git icon for fugitive buffers', function()
    vim.g.has_nf = true
    package.loaded['nvim-web-devicons'] = nil
    local buf = vim.api.nvim_get_current_buf()
    vim.api.nvim_buf_set_name(buf, 'fugitive:///tmp/repo/.git//')
    vim.b[buf].fugitive_type = 'index'
    vim.bo[buf].filetype = 'fugitive'

    local info = tab.info()
    local icons = require('minimal.utils.static.icons')
    assert.are.same('git', info.kind)
    assert.are.same('repo', info.name)
    assert.are.same(vim.trim(icons.Git), info.icon)
  end)

  it('ignores fzf picker windows when resolving tab info', function()
    write_file('src/main.lua')
    vim.cmd.edit('src/main.lua')
    vim.cmd.split()
    vim.cmd.enew()
    vim.bo.filetype = 'fzf'

    local info = tab.info()
    assert.are.same(1, info.win_count)
    assert.are.same('file', info.kind)
    assert.are.same('src/main', info.name)
  end)

  it('prefers the previous normal window while fzf has focus', function()
    write_file('a.lua')
    write_file('b.lua')
    vim.cmd.edit('a.lua')
    vim.cmd.vsplit('b.lua')
    local b_win = vim.api.nvim_get_current_win()
    vim.cmd('botright new')
    vim.bo.filetype = 'fzf'

    assert.are.same(
      b_win,
      tab.active_window(vim.api.nvim_get_current_tabpage())
    )
  end)

  it('ignores fzf preview windows when resolving tab info', function()
    write_file('src/main.lua')
    vim.cmd.edit('src/main.lua')
    local buf = vim.api.nvim_get_current_buf()
    local preview_win = vim.api.nvim_open_win(buf, false, {
      relative = 'editor',
      row = 0,
      col = 0,
      width = 10,
      height = 5,
    })
    vim.w[preview_win].fzf_lua_preview = true

    local info = tab.info()
    assert.are.same(1, info.win_count)
    assert.are.same('file', info.kind)
    assert.are.same('src/main', info.name)
  end)

  it('configures auto naming through setup', function()
    write_file('src/main.lua')
    vim.cmd.edit('src/main.lua')

    tab.configure({ strip_extension = false, parent_dir = false })
    local info = tab.info()
    assert.are.same('main.lua', info.name)

    tab.configure({ strip_extension = true, parent_dir = false })
    assert.are.same('main', tab.info().name)
  end)

  it('configures label extras through setup', function()
    write_file('src/main.lua')
    vim.cmd.edit('src/main.lua')
    vim.cmd.split()
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { 'changed' })

    tab.configure({
      icons = false,
      win_count = false,
      modified = false,
    })
    local info = tab.info()
    assert.are.same('', info.icon)
    assert.are.same(info.name, tab.label(info))

    tab.configure({
      icons = true,
      win_count = true,
      modified = true,
    })
    info = tab.info()
    assert.are.is_true(info.win_count > 1)
    assert.is_true(info.modified)
    local marker = vim.g.has_nf
        and vim.trim(require('minimal.utils.static.icons').CircleFilled)
      or '*'
    local parts = { info.name, string.format('[%d]', info.win_count), marker }
    if info.icon ~= '' then
      table.insert(parts, 1, info.icon)
    end
    assert.are.same(table.concat(parts, ' '), tab.label(info))
  end)

  it('supports custom icons through setup', function()
    write_file('src/main.lua')
    vim.cmd.edit('src/main.lua')
    tab.configure({ icon_overrides = { file = 'X' } })
    local info = tab.info()
    assert.are.same('X', info.icon)
    assert.are.same('X src/main', tab.label(info))
  end)

  it('resets omitted options on configure', function()
    write_file('src/main.lua')
    vim.cmd.edit('src/main.lua')
    tab.configure({
      strip_extension = false,
      parent_dir = false,
      icons = false,
      icon_overrides = { file = 'X' },
    })
    assert.are.same('main.lua', tab.info().name)

    tab.configure()
    local info = tab.info()
    assert.are.same('src/main', info.name)
    assert.are.same('', info.icon)
  end)

  it('uses a configured devicons loader', function()
    write_file('src/main.lua')
    vim.g.has_nf = true
    package.loaded['nvim-web-devicons'] = nil
    local calls = 0
    tab.set_devicons_loader(function()
      calls = calls + 1
      return {
        get_icon = function(name)
          if name == 'main.lua' then
            return 'L', 'DevIconLua'
          end
        end,
      }
    end)
    vim.cmd.edit('src/main.lua')

    local info = tab.info()
    assert.are.same('L', info.icon)
    assert.are.same('DevIconLua', info.icon_hl)
    assert.are.same(1, calls)
  end)

  it('resolves picker rename input without pinning auto names', function()
    write_file('src/main.lua')
    vim.cmd.edit('src/main.lua')

    assert.is_nil(tab.resolve_rename(nil, nil))
    assert.are.same('', tab.resolve_rename(nil, 'src/main'))
    assert.are.same('Pinned', tab.resolve_rename(nil, ' Pinned '))

    tab.set_name(nil, 'Pinned')
    assert.are.same('Pinned', tab.resolve_rename(nil, 'Pinned'))
    assert.are.same('Renamed', tab.resolve_rename(nil, 'Renamed'))
  end)

  it('moves tabs with wrap-around', function()
    vim.cmd('tabnew')
    vim.cmd('tabnew')
    vim.cmd('tabfirst')
    local tabs = vim.api.nvim_list_tabpages()
    assert.are.same(3, #tabs)

    tab.move(-1)
    assert.are.same(
      { tabs[2], tabs[3], tabs[1] },
      vim.api.nvim_list_tabpages()
    )

    tab.move(1)
    assert.are.same(tabs, vim.api.nvim_list_tabpages())

    tab.move(5)
    assert.are.same(
      { tabs[2], tabs[3], tabs[1] },
      vim.api.nvim_list_tabpages()
    )
  end)
end)
