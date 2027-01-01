require('minimal.core.keymaps')
vim.api.nvim_exec_autocmds('UIEnter', {})
vim.wait(1000, function()
  return vim.fn.maparg('<Tab>L', 'n') ~= ''
end, 10)

describe('[core][keymaps][tabs]', function()
  local old_cwd ---@type string

  ---Get the test marks of tabs in order
  ---@return string[]
  local function tab_order()
    local order = {} ---@type string[]
    for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
      table.insert(order, vim.t[tab]._test_mark or tostring(tab))
    end
    return order
  end

  ---Reset to tabs with the given marks and focus the first tab
  ---@param marks string[]
  ---@return nil
  local function reset_tabs(marks)
    vim.cmd('silent! tabonly!')
    vim.cmd('silent! only!')
    vim.cmd('silent! enew!')
    for i, mark in ipairs(marks) do
      if i > 1 then
        vim.cmd.tabnew()
      end
      vim.t._test_mark = mark
      vim.t._tabname = nil
    end
    vim.cmd.tabfirst()
  end

  ---Feed keys and execute mappings immediately
  ---@param keys string
  ---@return nil
  local function press(keys)
    vim.api.nvim_feedkeys(vim.keycode(keys), 'mx', false)
  end

  before_each(function()
    old_cwd = vim.fn.getcwd()
  end)

  after_each(function()
    vim.cmd('silent! tabonly!')
    vim.cmd('silent! only!')
    vim.cmd('silent! enew!')
    vim.cmd.cd(old_cwd)
  end)

  it('wraps the first tab to the end with <Tab>H', function()
    reset_tabs({ 'a', 'b', 'c' })
    press('<Tab>H')
    assert.are.same({ 'b', 'c', 'a' }, tab_order())
    assert.are.same('a', vim.t[vim.api.nvim_get_current_tabpage()]._test_mark)
  end)

  it('wraps the last tab to the start with <Tab>L', function()
    reset_tabs({ 'a', 'b', 'c' })
    vim.cmd.tablast()
    press('<Tab>L')
    assert.are.same({ 'c', 'a', 'b' }, tab_order())
    assert.are.same('c', vim.t[vim.api.nvim_get_current_tabpage()]._test_mark)
  end)

  it('respects counts for <Tab>L and <Tab>H', function()
    reset_tabs({ 'a', 'b', 'c', 'd' })
    press('2<Tab>L')
    assert.are.same({ 'b', 'c', 'a', 'd' }, tab_order())

    reset_tabs({ 'a', 'b', 'c', 'd' })
    press('3<Tab>H')
    assert.are.same({ 'b', 'a', 'c', 'd' }, tab_order())
  end)

  it('does not move when the count is a multiple of the tab count', function()
    reset_tabs({ 'a', 'b', 'c' })
    press('3<Tab>L')
    assert.are.same({ 'a', 'b', 'c' }, tab_order())
  end)
end)
