local tab_utils = require('minimal.utils.tab')

local fzf_lua_dir =
  vim.fs.joinpath(vim.fn.stdpath('data'), 'site/pack/core/opt/fzf-lua')
local has_fzf_lua = vim.fn.isdirectory(fzf_lua_dir) == 1
  and vim.fn.executable('fzf') == 1
if has_fzf_lua then
  vim.opt.rtp:append(fzf_lua_dir)
end

describe('[plugin][fzf-lua][tabs]', function()
  if not has_fzf_lua then
    pending('fzf-lua or fzf is not installed')
    return
  end

  local root ---@type string
  local old_cwd ---@type string
  local old_input ---@type function
  local old_fzf_exec ---@type function
  local captured ---@type table?
  local fzf_lua_loaded = false

  ---Run a function with the original `assert` instead of luassert
  ---
  ---fzf-lua uses `assert(value)` at module load time, which fails while
  ---plenary has replaced the global `assert` with luassert's version.
  ---@param fn function
  ---@return nil
  local function with_raw_assert(fn)
    local luassert_assert = _G.assert
    _G.assert = _G._PlenaryBustedOldAssert or luassert_assert
    local ok, err = pcall(fn)
    _G.assert = luassert_assert
    if not ok then
      error(err)
    end
  end

  ---Load the fzf-lua spec once
  ---@return nil
  local function ensure_fzf_lua()
    if fzf_lua_loaded then
      return
    end
    fzf_lua_loaded = true
    with_raw_assert(function()
      require('minimal.pack.specs.opt.fzf-lua').data.postload()
    end)
  end

  ---Capture the options passed by fzf.tabs()
  ---@return table opts
  local function load_tabs_opts()
    ensure_fzf_lua()
    local core = require('fzf-lua.core')
    if old_fzf_exec == nil then
      old_fzf_exec = core.fzf_exec
    end
    captured = nil
    core.fzf_exec = function(_, opts)
      captured = opts
    end
    require('fzf-lua').tabs()
    assert.is_table(captured)
    return captured --[[@as table]]
  end

  before_each(function()
    ensure_fzf_lua()
    old_cwd = vim.fn.getcwd()
    root = vim.fn.tempname()
    vim.fn.mkdir(vim.fs.joinpath(root, 'src'), 'p')
    vim.fn.writefile({ 'line' }, vim.fs.joinpath(root, 'src/main.lua'))
    vim.cmd('silent! tabonly!')
    vim.cmd('silent! only!')
    vim.cmd('silent! enew!')
    vim.t._tabname = nil
    vim.cmd.cd(root)
    vim.cmd.edit('src/main.lua')

    local fzf_utils = require('fzf-lua.utils')
    if old_input == nil then
      old_input = fzf_utils.input
    end
    fzf_utils.input = old_input
  end)

  after_each(function()
    local fzf_utils = require('fzf-lua.utils')
    if old_input then
      fzf_utils.input = old_input
    end
    if old_fzf_exec then
      require('fzf-lua.core').fzf_exec = old_fzf_exec
    end
    vim.cmd('silent! tabonly!')
    vim.cmd('silent! only!')
    vim.cmd('silent! enew!')
    vim.t._tabname = nil
    vim.cmd.cd(old_cwd)
    vim.fn.delete(root, 'rf')
  end)

  it('binds ctrl-r and alt-r to rename in the tab picker', function()
    local opts = load_tabs_opts()
    assert.is_function(opts.actions['ctrl-r'])
    assert.is_function(opts.actions['alt-r'])
    assert.are.same(opts.actions['ctrl-r'], opts.actions['alt-r'])
  end)

  it(
    'renames a tab through the picker action and prefills auto name',
    function()
      local opts = load_tabs_opts()
      local prefilled ---@type string?
      require('fzf-lua.utils').input = function(_, current)
        prefilled = current
        return 'Pinned'
      end

      opts.actions['ctrl-r']({ '1\t' })
      assert.are.same('src/main', prefilled)
      assert.are.same('Pinned', tab_utils.manual_name())
    end
  )

  it('does not pin an unchanged auto name through the picker', function()
    local opts = load_tabs_opts()
    require('fzf-lua.utils').input = function(_, current)
      return current
    end

    opts.actions['alt-r']({ '1\t' })
    assert.is_nil(tab_utils.manual_name())
  end)

  it('keeps the manual name when picker rename is cancelled', function()
    tab_utils.set_name(nil, 'Pinned')
    local opts = load_tabs_opts()
    require('fzf-lua.utils').input = function()
      return nil
    end

    opts.actions['alt-r']({ '1\t' })
    assert.are.same('Pinned', tab_utils.manual_name())
  end)
end)
