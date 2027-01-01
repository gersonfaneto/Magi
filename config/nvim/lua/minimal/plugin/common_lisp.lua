---@class minimal.plugin.common_lisp
local M = {}

local host = '127.0.0.1'
local port = 4005

---@param callback fun(open: boolean)
local function check_port(callback)
  local socket = assert(vim.uv.new_tcp())
  socket:connect(host, port, function(err)
    socket:close()
    vim.schedule(function()
      callback(err == nil)
    end)
  end)
end

---@param win integer
local function connect(win)
  if vim.api.nvim_win_is_valid(win) then
    vim.cmd('stopinsert')
    vim.api.nvim_set_current_win(win)
  end
  if vim.fn.exists(':ConjureConnect') ~= 2 then
    -- Normally Conjure is loaded lazily on FileType. Keep this fallback for
    -- sessions where the command was invoked before that event was handled.
    vim.g['conjure#filetype#lisp'] = 'minimal.conjure_lisp'
    local ok = pcall(vim.cmd, 'packadd conjure')
    if not ok then
      vim.notify('Conjure is not installed', vim.log.levels.WARN)
      return
    end
    -- packadd runs Conjure's setup, but its FileType autocmd does not fire
    -- retroactively for this buffer. Fire it so the client is attached.
    vim.api.nvim_exec_autocmds('FileType', {
      buffer = vim.api.nvim_get_current_buf(),
    })
  end
  vim.cmd('ConjureConnect')
end

---@param win integer
---@param attempts integer
local function wait_for_server(win, attempts)
  check_port(function(open)
    if open then
      connect(win)
      return
    end
    if attempts == 0 then
      vim.notify(
        string.format('Swank did not start on %s:%d', host, port),
        vim.log.levels.WARN
      )
      return
    end
    vim.defer_fn(function()
      wait_for_server(win, attempts - 1)
    end, 200)
  end)
end

function M.start()
  if vim.fn.executable('swank-server') == 0 then
    vim.notify(
      'swank-server is not installed; enable modules.dev.common-lisp',
      vim.log.levels.WARN
    )
    return
  end

  local win = vim.api.nvim_get_current_win()
  check_port(function(open)
    if open then
      connect(win)
      return
    end

    vim.cmd('botright split')
    vim.cmd('terminal swank-server')
    -- The first run compiles Swank into ASDF's cache, which can take a while.
    wait_for_server(win, 450)
  end)
end

function M.setup()
  if vim.g.loaded_common_lisp then
    return
  end
  vim.g.loaded_common_lisp = true

  vim.api.nvim_create_user_command('CommonLispStart', M.start, {
    desc = 'Start Swank and connect Conjure',
  })
end

return M
