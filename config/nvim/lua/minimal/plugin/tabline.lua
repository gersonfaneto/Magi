local utils = require('minimal.utils')
local tab_utils = require('minimal.utils.tab')

---@class minimal.tabline.opts : minimal.tab.opts
---@field padding {left:string,right:string}
---@field ellipsis? string

---@class minimal.tabline
local M = {}

---@return minimal.tabline.opts
local function default_opts()
  return {
    strip_extension = true,
    parent_dir = true,
    icons = true,
    win_count = true,
    modified = true,
    icon_overrides = {},
    padding = { left = ' ', right = ' ' },
    ellipsis = nil,
  }
end

---@type minimal.tabline.opts
M.opts = default_opts()

_G._tabline = M

---Lazily load the optional nvim-web-devicons plugin through the pack manager
---@return table?
local function load_devicons()
  local mod = package.loaded['nvim-web-devicons']
  if mod then
    return mod
  end
  local ok, spec = pcall(require, 'minimal.pack.specs.opt.nvim-web-devicons')
  if not ok or type(spec) ~= 'table' then
    return
  end
  local pack_ok, pack = pcall(require, 'minimal.utils.pack')
  if not pack_ok then
    return
  end
  pcall(pack.load, spec, pack.path(spec))
  mod = package.loaded['nvim-web-devicons']
  if type(mod) == 'table' then
    return mod
  end
end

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

---Render a single tab with optional icon highlight and click region
---@param info minimal.tab.info
---@param text string shrunk or full tab text including padding
---@param hl string tab highlight group
---@param leftpad string
---@return string
local function render_tab(info, text, hl, leftpad)
  local content = utils.stl.escape(text)
  local icon = info.icon
  if info.icon_hl and icon ~= '' then
    local prefix = utils.stl.escape(leftpad .. icon)
    if vim.startswith(content, prefix) then
      content = utils.stl.escape(leftpad)
        .. '%#'
        .. info.icon_hl
        .. '#'
        .. utils.stl.escape(icon)
        .. '%#'
        .. hl
        .. '#'
        .. content:sub(#prefix + 1)
    end
  end
  -- Notice that `%` characters in `content` are escaped to prevent unintended
  -- tabline evaluation
  return utils.stl.hl(string.format('%%%dT%s%%X', info.tabnr, content), hl)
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
      tabnames[tabnr] = render_tab(
        infos[tabnr],
        tabname,
        tabnr == tabnrcur and 'TabLineSel' or 'TabLine',
        leftpad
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
---
---Calling `setup()` again replaces the previous options with the defaults
---merged with `opts`.
---@param opts minimal.tabline.opts?
---@return nil
function M.setup(opts)
  M.opts = vim.tbl_deep_extend('force', default_opts(), opts or {})

  tab_utils.set_devicons_loader(load_devicons)
  tab_utils.configure(M.opts)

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
