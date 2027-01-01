local utils = require('minimal.utils')
local tab_utils = require('minimal.utils.tab')

---@class minimal.tabline.opts : minimal.tab.opts
---@field padding? {left?:string,right?:string}
---@field ellipsis? string

---@class minimal.tabline
local M = {}

---@type minimal.tabline.opts
M.opts = {
  padding = { left = ' ', right = ' ' },
}

_G._tabline = M

---Restore manual tab names saved in global variables
---@return nil
local function restore_names()
  for tabnr, tabid in ipairs(vim.api.nvim_list_tabpages()) do
    local name = vim.g['Tabname' .. tabnr]
    if type(name) == 'string' and name ~= '' then
      vim.t[tabid]._tabname = name
    end
  end
end

---Save manual tab names to global variables
---@return nil
local function save_names()
  for tabnr, tabid in ipairs(vim.api.nvim_list_tabpages()) do
    vim.g['Tabname' .. tabnr] = tab_utils.manual_name(tabid)
  end
end

setmetatable(M, {
  ---@return string
  __call = function()
    -- If tab-local tab name variable is not set but a global tab name variable
    -- exists for that tab, restore the tab-local tab name using the global tab
    -- name variable, this should only happen during or after session load once
    if not vim.g._tabline_name_restored then
      restore_names()
      vim.g._tabline_name_restored = true
    end

    -- Save manual tab names in global variables. Those are saved by number
    -- instead of id because tab ids are not preserved across sessions. Auto
    -- names are not saved and are resolved again on every render.
    save_names()

    local infos = tab_utils.infos()
    local tabnrcur = vim.fn.tabpagenr()
    local padding = M.opts.padding or {}
    local leftpad = padding.left or ' '
    local rightpad = padding.right or ' '

    local tabnames = {}
    for _, info in ipairs(infos) do
      table.insert(
        tabnames,
        string.format('%s%s%s', leftpad, tab_utils.label(info), rightpad)
      )
    end

    -- Shrink tabnames if tabline cannot fit into screen
    if vim.fn.strdisplaywidth(table.concat(tabnames)) > vim.go.columns then
      local ellipsis =
        vim.trim(M.opts.ellipsis or utils.static.icons.Ellipsis or '')
      local tabwidth = math.floor(vim.go.columns / #infos)
      local tabnameshrinkwidth = math.max(
        1,
        tabwidth - vim.fn.strdisplaywidth(ellipsis .. leftpad .. rightpad)
      )
      for i, tabname in ipairs(tabnames) do
        if vim.fn.strdisplaywidth(tabname) > tabwidth then
          tabnames[i] = string.format(
            '%s%s%s%s',
            leftpad,
            vim.fn.strcharpart(vim.trim(tabname), 0, tabnameshrinkwidth),
            ellipsis,
            rightpad
          )
        end
      end
    end

    -- Colorize and add click response
    for tabnr, tabname in ipairs(tabnames) do
      tabnames[tabnr] = utils.stl.hl(
        -- Notice that we escape `%` characters in `tabname` to prevent
        -- unintended tabline evaluation
        string.format('%%%dT%s%%X', tabnr, utils.stl.escape(tabname)),
        tabnr == tabnrcur and 'TabLineSel' or 'TabLine'
      )
    end

    return table.concat(tabnames)
  end,
})

---Rename a tab page
---@param tabid integer?
---@param name string?
---@return nil
function M.rename(tabid, name)
  tab_utils.set_name(tabid, name)
end

---Set up the tabline and its customization options
---@param opts minimal.tabline.opts?
---@return nil
function M.setup(opts)
  opts = opts or {}
  M.opts = vim.tbl_deep_extend('force', M.opts, opts)

  local tab_opts = vim.deepcopy(opts)
  tab_opts.padding = nil
  tab_opts.ellipsis = nil
  tab_utils.setup(tab_opts)

  if vim.g.loaded_tabline ~= nil then
    vim.cmd.redrawtabline()
    return
  end
  vim.g.loaded_tabline = true

  -- `:[count]TabRename [name]`
  -- 1. `[count]` works like `:[count]tabnew`
  -- 2. When `[name]` is omitted, clear the manual name and fallback to auto name
  vim.api.nvim_create_user_command('TabRename', function(cmd_opts)
    tab_utils.set_name(
      cmd_opts.count == -1 and vim.api.nvim_get_current_tabpage()
        or vim.api.nvim_list_tabpages()[cmd_opts.count],
      cmd_opts.fargs[1]
    )
  end, {
    nargs = '?',
    count = -1,
    addr = 'tabs',
    desc = 'Rename the current tab.',
    complete = function()
      local infos = tab_utils.infos()
      local tabnrcur = vim.fn.tabpagenr()
      local tabnamecur = infos[tabnrcur] and infos[tabnrcur].name or ''

      -- Make current tab's name first in the completion menu
      local compl = { tabnamecur } ---@type string[]
      local seen = { [tabnamecur] = true }
      for _, info in ipairs(infos) do
        if not seen[info.name] then
          seen[info.name] = true
          table.insert(compl, info.name)
        end
      end

      return compl
    end,
  })

  -- Preserve tab names across sessions
  vim.opt.sessionoptions:append('globals')

  local groupid = vim.api.nvim_create_augroup('minimal.tabline.name', {})

  vim.api.nvim_create_autocmd('UIEnter', {
    desc = 'Set flag to mark global tab names as restored.',
    group = groupid,
    once = true,
    callback = function()
      vim.g._tabline_name_restored = true
    end,
  })

  vim.api.nvim_create_autocmd('SessionLoadPost', {
    desc = 'Restore manual tab names after loading a session.',
    group = groupid,
    callback = function()
      restore_names()
      vim.g._tabline_name_restored = true
      vim.cmd.redrawtabline()
    end,
  })

  vim.api.nvim_create_autocmd('TabClosed', {
    desc = 'Clear global tab name variable for closed tabs.',
    group = groupid,
    callback = function(args)
      vim.g['Tabname' .. args.file] = nil
    end,
  })

  vim.opt.tabline = "%!v:lua.require'minimal.plugin.tabline'()"
end

return M
