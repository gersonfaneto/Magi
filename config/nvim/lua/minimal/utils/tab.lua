---@alias minimal.tab.kind 'file'|'directory'|'terminal'|'empty'|'git'

---@class minimal.tab.info
---@field tab integer tabpage id
---@field tabnr integer 1-based tabpage number
---@field name string resolved display name
---@field manual? string manual name overriding auto name
---@field auto string automatically resolved name
---@field detail? string parent directory name
---@field cwd string tab cwd
---@field win_count integer number of normal windows
---@field modified boolean whether the tab's active buffer is modified
---@field kind minimal.tab.kind
---@field icon string trimmed icon glyph (empty without Nerd Fonts)
---@field icon_hl? string highlight group of the icon

---@class minimal.tab.opts
---@field strip_extension boolean strip file extensions from auto names
---@field parent_dir boolean prefix file names with their parent directory
---@field icons boolean show tab icons
---@field win_count boolean show window counts for tabs with multiple windows
---@field modified boolean show a marker for modified buffers
---@field icon_overrides table<string, string> custom icons by tab kind

---@class minimal.utils.tab
local M = {}

---@type minimal.tab.opts
M.opts = {
  strip_extension = true,
  parent_dir = true,
  icons = true,
  win_count = true,
  modified = true,
  icon_overrides = {},
}

---Configure tab display options
---@param opts minimal.tab.opts?
---@return nil
function M.setup(opts)
  M.opts = vim.tbl_deep_extend('force', M.opts, opts or {})
end

---Check whether a tabpage is valid
---@param tab integer
---@return boolean
local function valid(tab)
  return vim.api.nvim_tabpage_is_valid(tab)
end

---Get basename of a path, ignoring empty/root results
---@param path string?
---@return string?
local function basename(path)
  if not path or path == '' then
    return
  end
  local name = vim.fs.basename(vim.fs.normalize(path))
  if not name or name == '' or name == '.' or name == '/' then
    return
  end
  return name
end

---Get basename of the parent directory of a path
---@param path string?
---@return string?
local function parent_name(path)
  if not path or path == '' then
    return
  end
  return basename(vim.fs.dirname(vim.fs.normalize(path)))
end

---Check whether a window belongs to fzf-lua's transient interface
---@param win integer
---@return boolean
local function is_fzf_win(win)
  local buf = vim.api.nvim_win_get_buf(win)
  return vim.bo[buf].filetype == 'fzf'
end

---List non-floating, non-fzf windows of a tabpage
---@param tab integer
---@return integer[]
function M.windows(tab)
  local wins = {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
    if
      vim.api.nvim_win_get_config(win).relative == ''
      and not is_fzf_win(win)
    then
      table.insert(wins, win)
    end
  end
  return wins
end

---Strip the last extension from a filename
---@param name string
---@return string
local function strip_extension(name)
  if not M.opts.strip_extension then
    return name
  end
  local stem = vim.fn.fnamemodify(name, ':r')
  if not stem or stem == '' then
    return name
  end
  return stem
end

---Resolve a display name for a normal file path as `parent/filename`
---@param path string
---@return string? name
---@return string? detail
local function file_name(path)
  local base = basename(path)
  if not base then
    return
  end
  local stem = strip_extension(base)
  local parent = parent_name(path)
  if M.opts.parent_dir and parent then
    return parent .. '/' .. stem, parent
  end
  return stem, parent
end

---Check whether a buffer belongs to vim-fugitive
---@param buf integer
---@param name string
---@param filetype string
---@return boolean
local function is_fugitive(buf, name, filetype)
  if vim.startswith(name, 'fugitive://') then
    return true
  end
  if filetype == 'fugitive' then
    return true
  end
  local ftype = vim.b[buf].fugitive_type
  return type(ftype) == 'string' and ftype ~= ''
end

---Resolve a display name for a vim-fugitive buffer
---@param buf integer
---@param name string
---@return string name
---@return string? detail
local function fugitive_name(buf, name)
  local ftype = vim.b[buf].fugitive_type
  local repo, object = name:match('^fugitive://(.-)/%.git//(.*)$')
  if not repo then
    repo, object = name:match('^fugitive://(.-)/%.git/?$'), ''
  end
  if not repo then
    return basename(name:gsub('^fugitive://', '')) or 'git', nil
  end
  local repo_name = basename(repo)
  if not object or object == '' or ftype == 'index' then
    return repo_name or 'git', parent_name(repo)
  end
  if ftype == 'commit' or object:match('^%x+$') then
    return object:sub(1, 7), repo_name
  end
  local file = object:match('^%x+/(.+)$') or object
  if ftype == 'blob' or object:match('/') then
    local display, detail = file_name(file)
    if display then
      return display, detail or repo_name
    end
  end
  return basename(object) or repo_name or 'git', repo_name
end

---Resolve an auto name from a buffer
---@param buf integer
---@param cwd string
---@return string auto
---@return string? detail
---@return minimal.tab.kind
---@return string? icon_path
local function buffer_name(buf, cwd)
  local bt = vim.bo[buf].buftype
  local filetype = vim.bo[buf].filetype
  local name = vim.api.nvim_buf_get_name(buf)

  if bt == 'terminal' then
    local title = vim.b[buf].term_title
    if type(title) == 'string' and vim.trim(title) ~= '' then
      return vim.trim(title), parent_name(cwd), 'terminal', nil
    end
    local cwd_name = basename(cwd)
    if cwd_name then
      return cwd_name, parent_name(cwd), 'terminal', nil
    end
    return 'terminal', nil, 'terminal', nil
  end

  if vim.startswith(name, 'oil://') then
    local path = vim.fs.normalize((name:gsub('^oil://', '')))
    local dir = basename(path) or basename(cwd)
    return dir or 'directory',
      parent_name(path) or parent_name(cwd),
      'directory',
      nil
  end

  if name ~= '' and is_fugitive(buf, name, filetype) then
    local display, detail = fugitive_name(buf, name)
    return display, detail, 'git', name
  end

  if name ~= '' then
    if vim.fn.isdirectory(name) == 1 then
      local base = basename(name)
      if base then
        return base, parent_name(name), 'directory', nil
      end
    end
    local display, detail = file_name(name)
    if display then
      return display, detail, 'file', name
    end
  end

  local cwd_name = basename(cwd)
  if cwd_name then
    return cwd_name, parent_name(cwd), 'directory', nil
  end

  return 'Empty', nil, 'empty', nil
end

---Whether loading nvim-web-devicons has been attempted
local devicons_attempted = false

---Load nvim-web-devicons if it is available
---@return table?
local function get_devicons()
  if not vim.g.has_nf then
    return
  end
  local mod = package.loaded['nvim-web-devicons']
  if mod then
    return mod
  end
  if devicons_attempted then
    return
  end
  devicons_attempted = true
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

---Resolve the icon and highlight group for a tab kind
---@param kind minimal.tab.kind
---@param path? string
---@return string icon
---@return string? icon_hl
local function resolve_icon(kind, path)
  if not M.opts.icons then
    return '', nil
  end
  local override = M.opts.icon_overrides[kind]
  if type(override) == 'string' and override ~= '' then
    return vim.trim(override), nil
  end
  if not vim.g.has_nf then
    return '', nil
  end
  local icons = require('minimal.utils.static.icons')
  if kind == 'git' then
    local dev = get_devicons()
    if dev then
      local icon, hl = dev.get_icon('git', 'git')
      if icon and icon ~= '' then
        return vim.trim(icon), hl
      end
    end
    return vim.trim(icons.Git or ''), nil
  end
  if kind == 'directory' then
    return vim.trim(icons.Folder or ''), nil
  end
  if kind == 'terminal' then
    return vim.trim(icons.Terminal or ''), nil
  end
  if kind == 'file' then
    local base = path and basename(path)
    local dev = base and get_devicons()
    if dev and base then
      local icon, hl = dev.get_icon(base, nil, { default = true })
      if icon and icon ~= '' then
        return vim.trim(icon), hl
      end
    end
    return vim.trim(icons.File or ''), nil
  end
  return '', nil
end

---Get the 1-based tabpage number for a tabpage id
---@param tab integer
---@return integer?
local function tab_number(tab)
  for tabnr, tabid in ipairs(vim.api.nvim_list_tabpages()) do
    if tabid == tab then
      return tabnr
    end
  end
end

---Get the manual name of a tabpage, if any
---@param tab integer?
---@return string?
function M.manual_name(tab)
  tab = tab or vim.api.nvim_get_current_tabpage()
  if not valid(tab) then
    return
  end
  local name = vim.t[tab]._tabname
  if type(name) ~= 'string' or name == '' then
    return
  end
  return name
end

---Set or clear the manual name of a tabpage
---
---Passing `nil` or an empty string clears the manual name so the tab falls back
---to its auto name.
---@param tab integer?
---@param name string?
---@return nil
function M.set_name(tab, name)
  tab = tab or vim.api.nvim_get_current_tabpage()
  if not valid(tab) then
    return
  end
  name = name and vim.trim(name) or nil
  if name == '' then
    name = nil
  end
  vim.t[tab]._tabname = name
  vim.cmd.redrawtabline()
end

---Compute the auto name of a tabpage
---@param tab integer?
---@param tabnr integer?
---@return string
function M.auto_name(tab, tabnr)
  local info = M.info(tab, tabnr)
  return info and info.auto or 'Empty'
end

---Get the display name of a tabpage without duplicate disambiguation
---@param tab integer?
---@return string
function M.name(tab)
  tab = tab or vim.api.nvim_get_current_tabpage()
  local manual = M.manual_name(tab)
  if manual then
    return manual
  end
  return M.auto_name(tab)
end

---Get information about a tabpage
---@param tab integer?
---@param tabnr integer?
---@return minimal.tab.info?
function M.info(tab, tabnr)
  tab = tab or vim.api.nvim_get_current_tabpage()
  if not valid(tab) then
    return
  end
  tabnr = tabnr or tab_number(tab)
  if not tabnr then
    return
  end

  local wins = M.windows(tab)
  local current_win = vim.api.nvim_tabpage_get_win(tab)
  local active_win = current_win
  if is_fzf_win(current_win) and wins[1] then
    active_win = wins[1]
  end
  local cwd = vim.fn.getcwd(active_win, tabnr)
  local auto, detail, kind, icon_path, modified

  if #wins == 1 then
    local win = wins[1]
    local buf = vim.api.nvim_win_get_buf(win)
    auto, detail, kind, icon_path = buffer_name(buf, cwd)
    modified = vim.bo[buf].modified
  elseif #wins > 1 then
    auto = basename(cwd) or 'Empty'
    detail = parent_name(cwd)
    kind = 'directory'
    modified = vim.bo[vim.api.nvim_win_get_buf(active_win)].modified
  else
    auto = basename(cwd) or 'Empty'
    detail = parent_name(cwd)
    kind = 'directory'
    modified = false
  end

  local icon, icon_hl = resolve_icon(kind, icon_path)
  local manual = M.manual_name(tab)
  return {
    tab = tab,
    tabnr = tabnr,
    name = manual or auto,
    manual = manual,
    auto = auto,
    detail = detail,
    cwd = cwd,
    win_count = #wins,
    modified = modified,
    kind = kind,
    icon = icon,
    icon_hl = icon_hl,
  }
end

---Get resolved information for all tabpages
---
---Duplicate auto names are disambiguated with a numbered suffix. Manual names
---are kept as-is.
---@return minimal.tab.info[]
function M.infos()
  local tabs = vim.api.nvim_list_tabpages()
  local infos = {} ---@type minimal.tab.info[]

  for tabnr, tab in ipairs(tabs) do
    local info = M.info(tab, tabnr)
    if info then
      infos[tabnr] = info
    end
  end

  local used = {}
  for _, info in ipairs(infos) do
    if info.manual then
      used[info.manual] = true
    end
  end

  for _, info in ipairs(infos) do
    if info.manual then
      info.name = info.manual
    else
      local base = info.auto
      local name = base
      local suffix = 2
      while used[name] do
        name = string.format('%s (%d)', base, suffix)
        suffix = suffix + 1
      end
      used[name] = true
      info.name = name
    end
  end

  return infos
end

---Build the shared display label of a tab
---@param info minimal.tab.info
---@return string
function M.label(info)
  local parts = {}
  if M.opts.icons and info.icon ~= '' then
    table.insert(parts, info.icon)
  end
  table.insert(parts, info.name)
  if M.opts.win_count and info.win_count > 1 then
    table.insert(parts, string.format('[%d]', info.win_count))
  end
  if M.opts.modified and info.modified then
    local marker = '*'
    if vim.g.has_nf then
      local icons = require('minimal.utils.static.icons')
      marker = vim.trim(icons.CircleFilled or '') or '*'
      if marker == '' then
        marker = '*'
      end
    end
    table.insert(parts, marker)
  end
  return table.concat(parts, ' ')
end

---Move the current tabpage by a number of positions, wrapping around
---@param delta integer
---@return nil
function M.move(delta)
  local total = vim.fn.tabpagenr('$')
  if total <= 1 then
    return
  end
  local current = vim.fn.tabpagenr() - 1
  local target = (current + delta) % total
  if target ~= current then
    -- `:tabmove {N}` inserts after tab page N, and removing the current tab
    -- shifts that page when moving right.
    local arg = target > current and target + 1 or target
    vim.cmd.tabmove(arg)
  end
end

---Check if a tab page is empty
---A tab page is considered 'empty' if it has a single empty window
---@param tab integer? default to current tab page
---@return boolean
function M.is_empty(tab)
  tab = tab or vim.api.nvim_get_current_tabpage()
  if not vim.api.nvim_tabpage_is_valid(tab) then
    return true
  end

  local wins = vim.api.nvim_tabpage_list_wins(tab)
  if #wins > 1 then
    return false
  end
  return require('minimal.utils.win').is_empty(wins[1])
end

return M
