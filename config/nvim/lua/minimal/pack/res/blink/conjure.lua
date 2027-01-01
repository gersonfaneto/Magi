---@class minimal.pack.res.blink.conjure
local Source = {}

---Conjure's completion kinds mapped to blink.cmp kinds
---@type table<string, table<string, string>>
local kind_map = {
  clojure = {
    C = 'Class',
    F = 'Function',
    K = 'Keyword',
    L = 'Variable',
    M = 'Method',
    N = 'Module',
    R = 'File',
    S = 'Function',
    V = 'Variable',
  },
  fennel = {
    boolean = 'Value',
    ['function'] = 'Function',
    ['nil'] = 'Value',
    number = 'Value',
    string = 'Value',
    table = 'Struct',
  },
}

---Create a new Conjure completion source
---@param _ table
---@param _config blink.cmp.SourceProviderConfig
---@return blink.cmp.Source
function Source.new(_, _config) -- luacheck: no unused args
  return setmetatable({}, { __index = Source })
end

---Whether Conjure has an active client for the current buffer
---@return boolean
function Source:enabled() -- luacheck: no unused args
  local ok, client = pcall(require, 'conjure.client')
  return ok and client.current() ~= nil
end

---Characters that should retrigger completion
---@return string[]
function Source:get_trigger_characters() -- luacheck: no unused args
  return { '/', '.', ':', '-', '*', '+', '!', '?' }
end

---Characters allowed in a qualified Clojure symbol, including Java package
---separators (`.`) and namespace separators (`/`)
local symbol_chars = "[%w_./:?!*+<>=&$#%%'-]"

---Get the symbol before the cursor, including namespace/package qualifiers
---@param line string
---@param col number
---@return string
local function get_prefix(line, col)
  return line:sub(1, col):match('(' .. symbol_chars .. '+)$') or ''
end

---Fetch completions from the Conjure client asynchronously
---@param ctx blink.cmp.Context
---@param resolve fun(response: blink.cmp.CompletionResponse)
---@return nil
function Source:get_completions(ctx, resolve) -- luacheck: no unused args
  local eval = require('conjure.eval')
  local Kind = require('blink.cmp.types').CompletionItemKind
  local filetype = vim.bo[ctx.bufnr].filetype
  local kinds = kind_map[filetype]

  -- Include qualified names so `java.util.` and `clojure.string/` complete
  local prefix = get_prefix(ctx.line, ctx.cursor[2])

  eval.completions(prefix, function(results)
    local items = {}
    for _, completion in ipairs(results or {}) do
      local kind = kinds and completion.kind and kinds[completion.kind]

      ---@type blink.cmp.CompletionItem
      local item = {
        label = completion.word,
        kind = kind and Kind[kind] or nil,
      }

      if completion.menu then
        item.labelDetails = { description = completion.menu }
      end

      if completion.info then
        item.documentation = {
          kind = 'plaintext',
          value = completion.info,
        }
      end

      table.insert(items, item)
    end

    vim.schedule(function()
      resolve({
        is_incomplete_forward = false,
        is_incomplete_backward = false,
        items = items,
      })
    end)
  end)
end

return Source
