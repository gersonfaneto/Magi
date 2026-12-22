local utils = require('minimal.plugin.winbar.utils')
local configs = require('minimal.plugin.winbar.configs')
local bar = require('minimal.plugin.winbar.bar')
local groupid = vim.api.nvim_create_augroup('minimal.winbar.sources.lsp', {})
local initialized = false

---@type table<integer, minimal.winbar.sources.lsp.document_symbol[]>
local lsp_buf_symbols = {}
setmetatable(lsp_buf_symbols, {
  __index = function(_, k)
    lsp_buf_symbols[k] = {}
    return lsp_buf_symbols[k]
  end,
})

---@alias minimal.winbar.sources.lsp.client table

---@class minimal.winbar.sources.lsp.loc
---@field uri string
---@field range minimal.lsp.range

---@class minimal.winbar.sources.lsp.document_symbol
---@field name string
---@field kind integer
---@field tags? table
---@field deprecated? boolean
---@field detail? string
---@field range? minimal.lsp.range
---@field selectionRange? minimal.lsp.range
---@field children? minimal.winbar.sources.lsp.document_symbol[]

---@class minimal.winbar.sources.lsp.symbol_info
---@field name string
---@field kind integer
---@field tags? table
---@field deprecated? boolean
---@field location? minimal.winbar.sources.lsp.loc
---@field containerName? string

---@class minimal.winbar.sources.lsp.symbol_info_tree : minimal.winbar.sources.lsp.symbol_info
---@field parent? minimal.winbar.sources.lsp.symbol_info_tree
---@field children? minimal.winbar.sources.lsp.symbol_info_tree[]
---@field siblings? minimal.winbar.sources.lsp.symbol_info_tree[]

---@alias minimal.winbar.sources.lsp.symbol minimal.winbar.sources.lsp.document_symbol|minimal.winbar.sources.lsp.symbol_info

-- Map symbol number to symbol kind
-- stylua: ignore start
local symbol_kind_names = setmetatable({
  [1]  = 'File',
  [2]  = 'Module',
  [3]  = 'Namespace',
  [4]  = 'Package',
  [5]  = 'Class',
  [6]  = 'Method',
  [7]  = 'Property',
  [8]  = 'Field',
  [9]  = 'Constructor',
  [10] = 'Enum',
  [11] = 'Interface',
  [12] = 'Function',
  [13] = 'Variable',
  [14] = 'Constant',
  [15] = 'String',
  [16] = 'Number',
  [17] = 'Boolean',
  [18] = 'Array',
  [19] = 'Object',
  [20] = 'Keyword',
  [21] = 'Null',
  [22] = 'EnumMember',
  [23] = 'Struct',
  [24] = 'Event',
  [25] = 'Operator',
  [26] = 'TypeParameter',
}, {
  __index = function()
    return ''
  end,
})
-- stylua: ignore end

---@alias minimal.winbar.sources.lsp.symbol_type 'SymbolInformation'|'DocumentSymbol'

---Return type of the symbol table
---@param symbols minimal.winbar.sources.lsp.symbol[] symbol table
---@return minimal.winbar.sources.lsp.symbol_type? type symbol type
local function symbol_type(symbols)
  if symbols[1] and symbols[1].location then
    return 'SymbolInformation'
  end
  if symbols[1] and symbols[1].range then
    return 'DocumentSymbol'
  end
end

---Convert LSP DocumentSymbol into winbar symbol
---@param document_symbol minimal.winbar.sources.lsp.document_symbol LSP DocumentSymbol
---@param buf integer buffer number
---@param win integer window number
---@param siblings minimal.winbar.sources.lsp.document_symbol[]? siblings of the symbol
---@param idx integer? index of the symbol in siblings
---@return minimal.winbar.symbol
local function convert_document_symbol(
  document_symbol,
  buf,
  win,
  siblings,
  idx
)
  local kind = symbol_kind_names[document_symbol.kind]
  return bar.winbar_symbol:new(setmetatable({
    buf = buf,
    win = win,
    name = document_symbol.name,
    icon = configs.opts.icons.kinds.symbols[kind],
    icon_hl = 'WinBarIconKind' .. kind,
    range = document_symbol.range,
    sibling_idx = idx,
  }, {
    __index = function(self, k)
      if k == 'children' then
        if not document_symbol.children then
          return nil
        end
        self.children = vim.tbl_map(function(child)
          return convert_document_symbol(child, buf, win)
        end, document_symbol.children)
        return self.children
      end

      if k == 'siblings' then
        if not siblings then
          return nil
        end
        self.siblings = vim.tbl_map(function(sibling)
          return convert_document_symbol(sibling, buf, win, siblings)
        end, siblings)
        return self.siblings
      end
    end,
  }))
end

---Convert LSP DocumentSymbol[] into a list of winbar symbols
---Side effect: change winbar_symbols
---LSP Specification document: https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/
---@param lsp_symbols minimal.winbar.sources.lsp.document_symbol[]
---@param winbar_symbols minimal.winbar.symbol[] (reference to) winbar symbols
---@param buf integer buffer number
---@param win integer window number
---@param cursor integer[] cursor position
local function convert_document_symbol_list(
  lsp_symbols,
  winbar_symbols,
  buf,
  win,
  cursor
)
  if #winbar_symbols >= configs.opts.sources.lsp.max_depth then
    return
  end

  -- Parse in reverse order so that the symbol with the largest start position
  -- is preferred
  for idx, symbol in vim.iter(lsp_symbols):enumerate():rev() do
    if utils.lsp.range_contains_cursor(symbol.range, cursor) then
      if
        vim.tbl_contains(
          configs.opts.sources.lsp.valid_symbols,
          symbol_kind_names[symbol.kind]
        )
      then
        table.insert(
          winbar_symbols,
          convert_document_symbol(symbol, buf, win, lsp_symbols, idx)
        )
      end
      if symbol.children then
        convert_document_symbol_list(
          symbol.children,
          winbar_symbols,
          buf,
          win,
          cursor
        )
      end
      return
    end
  end
end

---Convert LSP SymbolInformation[] into DocumentSymbol[]
---@param symbols minimal.winbar.sources.lsp.symbol LSP symbols
---@return minimal.winbar.sources.lsp.document_symbol[]
local function unify(symbols)
  if symbol_type(symbols) == 'DocumentSymbol' or vim.tbl_isempty(symbols) then
    return symbols
  end
  -- Convert SymbolInformation[] to DocumentSymbol[]
  for _, sym in ipairs(symbols) do
    sym.range = sym.location.range
  end
  local document_symbols = { symbols[1] }
  -- According to the result get from pylsp, the SymbolInformation list is
  -- ordered in increasing order by the start position of the range, so a
  -- symbol can only be a child or a sibling of the previous symbol in the
  -- same list
  for list_idx, sym in vim.iter(symbols):enumerate():skip(1) do
    local prev = symbols[list_idx - 1] --[[@as minimal.winbar.sources.lsp.symbol_info_tree]]
    -- If the symbol is a child of the previous symbol
    if utils.lsp.range_contains(prev.location.range, sym.location.range) then
      sym.parent = prev
    else -- Else the symbol is a sibling of the previous symbol
      sym.parent = prev.parent
    end
    if sym.parent then
      sym.parent.children = sym.parent.children or {}
      table.insert(sym.parent.children, sym)
    else
      table.insert(document_symbols, sym)
    end
  end
  return document_symbols
end

---@class minimal.winbar.sources.lsp.pending_request
---@field client vim.lsp.Client
---@field id? integer
---@field canceled? boolean
---@field done? boolean

---@class minimal.winbar.sources.lsp.buf_state
---@field token integer
---@field active boolean
---@field pending minimal.winbar.sources.lsp.pending_request?

---@type table<integer, minimal.winbar.sources.lsp.buf_state>
local buf_states = {}

---Get the request state of a buffer
---@param buf integer
---@return minimal.winbar.sources.lsp.buf_state
local function get_buf_state(buf)
  local state = buf_states[buf]
  if not state then
    state = { token = 0, active = false, pending = nil }
    buf_states[buf] = state
  end
  return state
end

---Cancel the pending request of a buffer
---@param state minimal.winbar.sources.lsp.buf_state
---@return nil
local function cancel_pending_request(state)
  local pending = state.pending
  state.pending = nil
  if pending then
    pending.canceled = true
    if pending.id and pending.client then
      pending.client:cancel_request(pending.id)
    end
  end
end

---Refresh winbars attached to the given buffer
---@param buf integer
---@return nil
local function refresh_winbars(buf)
  utils.bar.exec('update', { buf = buf })
end

---Update LSP symbols for given buffer
---Side effect: update symbol_list
---@param buf integer buffer handler
---@param ttl integer? limit the number of recursive requests, default 60
local function update_symbols(buf, ttl)
  ttl = ttl or configs.opts.sources.lsp.request.ttl_init
  if ttl <= 0 or not vim.api.nvim_buf_is_valid(buf) then
    local state = buf_states[buf]
    if state then
      state.token = state.token + 1
      state.active = false
      cancel_pending_request(state)
    end
    lsp_buf_symbols[buf] = nil
    return
  end

  local state = get_buf_state(buf)
  -- Start a new request chain: invalidate stale callbacks/retries and cancel
  -- previous pending request for this buffer only
  state.token = state.token + 1
  local token = state.token
  state.active = true
  cancel_pending_request(state)

  ---@param current_ttl integer
  local function retry_after(current_ttl)
    vim.defer_fn(function()
      if state.token ~= token then
        return
      end
      if current_ttl - 1 <= 0 then
        state.active = false
        lsp_buf_symbols[buf] = nil
        return
      end
      update_symbols(buf, current_ttl - 1)
    end, configs.opts.sources.lsp.request.interval)
  end

  ---@type vim.lsp.Client
  local client = vim.lsp.get_clients({
    bufnr = buf,
    method = 'textDocument/documentSymbol',
  })[1]
  if not client then
    retry_after(ttl)
    return
  end

  ---@type minimal.winbar.sources.lsp.pending_request
  local pending = { client = client }
  state.pending = pending

  ---@diagnostic disable: param-type-mismatch, inject-field
  local _, request_id = client:request(
    'textDocument/documentSymbol',
    { textDocument = vim.lsp.util.make_text_document_params(buf) },
    function(err, symbols, _)
      if state.token ~= token or pending.canceled or pending.done then
        return
      end
      pending.done = true
      if state.pending == pending then
        state.pending = nil
      end

      if err then
        if err.code == vim.lsp.protocol.ErrorCodes.RequestCancelled then
          state.active = false
          return
        end
        retry_after(ttl)
        return
      end
      if not symbols or vim.tbl_isempty(symbols) then
        retry_after(ttl)
        return
      end

      -- Unify symbols to common format and sort by position since LSP
      -- responses can be disordered i.e. later symbols can appear first
      lsp_buf_symbols[buf] = unify(symbols)

      ---@param s1 minimal.winbar.sources.lsp.document_symbol
      ---@param s2 minimal.winbar.sources.lsp.document_symbol
      ---@return boolean precedes true if `s1` appears before `s2`
      table.sort(lsp_buf_symbols[buf], function(s1, s2)
        local l1, l2, c1, c2 =
          s1.range.start.line,
          s2.range.start.line,
          s1.range.start.character,
          s2.range.start.character

        -- Pitfall: don't use `l1 == l2 and c1 <= c2` here as sort algorithm is
        -- not stable and we shouldn't return `true` for two elements with equal
        -- total order, i.e. symbols with the same start position (both line &
        -- column), else lua will throw the error: 'invalid order function for
        -- sorting', see:
        -- - https://blog.csdn.net/twwk120120/article/details/102697411
        -- - https://www.lua.org/manual/5.4/manual.html#pdf-table.sort
        -- - https://github.com/Bekaboo/dropbar.nvim/issues/255
        return l1 < l2 or l1 == l2 and c1 < c2
      end)

      state.active = false
      refresh_winbars(buf)
    end,
    buf
  )
  pending.id = request_id
  if not request_id and not pending.done and not pending.canceled then
    pending.done = true
    if state.pending == pending then
      state.pending = nil
    end
    retry_after(ttl)
  end
  ---@diagnostic enable: param-type-mismatch, inject-field
end

---Attach LSP symbol getter to buffer
---@param buf integer buffer handler
local function attach(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end

  if vim.b[buf].winbar_lsp_attached then
    return
  end

  update_symbols(buf)
  vim.b[buf].winbar_lsp_attached = vim.api.nvim_create_autocmd(
    -- In `nvim_create_autocmd`, `pattern` cannot used with `buf`, so we
    -- simply filter the events table discard the `pattern` key
    vim
      .iter(configs.opts.bar.update_events.buf)
      :map(
        ---@param event minimal.winbar.event
        ---@return string
        function(event)
          return type(event) == 'table' and event.event or event
        end
      )
      :totable(),
    {
      group = groupid,
      buffer = buf,
      callback = function(args)
        update_symbols(args.buf)
      end,
    }
  )
end

---Detach LSP symbol getter from buffer
---@param buf integer buffer handler
local function detach(buf)
  local state = buf_states[buf]
  if state then
    state.token = state.token + 1
    state.active = false
    cancel_pending_request(state)
    buf_states[buf] = nil
  end

  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end

  if vim.b[buf].winbar_lsp_attached then
    vim.api.nvim_del_autocmd(vim.b[buf].winbar_lsp_attached)
    vim.b[buf].winbar_lsp_attached = nil
    lsp_buf_symbols[buf] = nil
    local bars = rawget(_G._winbar.bars, buf)
    if bars then
      for _, winbar in pairs(bars) do
        winbar:update()
      end
    end
  end
end

---Initialize lsp source
---@return nil
local function init()
  if initialized then
    return
  end
  initialized = true

  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if
      not vim.tbl_isempty(vim.lsp.get_clients({
        bufnr = buf,
        method = 'textDocument/documentSymbol',
      }))
    then
      attach(buf)
    end
  end

  vim.api.nvim_create_autocmd({ 'LspAttach' }, {
    desc = 'Attach LSP symbol getter to buffer when an LS that supports documentSymbol attaches.',
    group = groupid,
    callback = function(args)
      local client = vim.lsp.get_client_by_id(args.data.client_id)
      if client and client:supports_method('textDocument/documentSymbol') then
        attach(args.buf)
      end
    end,
  })

  vim.api.nvim_create_autocmd({ 'LspDetach' }, {
    desc = 'Detach LSP symbol getter from buffer when no LS supporting documentSymbol is attached.',
    group = groupid,
    -- Schedule to wait for lsp that triggers `LspDetach` to actually detach
    callback = vim.schedule_wrap(function(args)
      if
        vim.tbl_isempty(vim.lsp.get_clients({
          bufnr = args.buf,
          method = 'textDocument/documentSymbol',
        }))
      then
        detach(args.buf)
      end
    end),
  })

  vim.api.nvim_create_autocmd({ 'BufDelete', 'BufUnload', 'BufWipeOut' }, {
    desc = 'Detach LSP symbol getter from buffer on buffer delete/unload/wipeout.',
    group = groupid,
    callback = function(args)
      detach(args.buf)
    end,
  })

  vim.api.nvim_create_autocmd('LspProgress', {
    desc = 'Refresh winbar when LSP progress ends.',
    group = groupid,
    pattern = 'end',
    callback = function(args)
      local client_id = args.data and args.data.client_id
      local client = client_id and vim.lsp.get_client_by_id(client_id)
      if
        not client
        or not client:supports_method('textDocument/documentSymbol')
      then
        return
      end
      for buf, _ in pairs(client.attached_buffers or {}) do
        if vim.api.nvim_buf_is_valid(buf) then
          local state = buf_states[buf]
          if not state or not state.active then
            update_symbols(buf)
          end
        end
      end
    end,
  })
end

---Get winbar symbols from buffer according to cursor position
---@param buf integer buffer handler
---@param win integer window handler
---@param cursor integer[] cursor position
---@return minimal.winbar.symbol[] symbols winbar symbols
local function get_symbols(buf, win, cursor)
  buf = vim._resolve_bufnr(buf)
  if
    not vim.api.nvim_buf_is_valid(buf) or not vim.api.nvim_win_is_valid(win)
  then
    return {}
  end

  if not initialized then
    init()
  end

  local result = {}
  convert_document_symbol_list(lsp_buf_symbols[buf], result, buf, win, cursor)
  utils.bar.set_min_widths(result, configs.opts.sources.lsp.min_widths)
  return result
end

return { get_symbols = get_symbols }
