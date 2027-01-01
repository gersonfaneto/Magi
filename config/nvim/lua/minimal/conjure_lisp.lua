---@class minimal.conjure_lisp
local swank = require('conjure.client.common-lisp.swank')
local M = {}
for key, value in pairs(swank) do
  M[key] = value
end

-- Conjure's stock Common Lisp client connects from on-load, which raises an
-- error notification in every Lisp buffer while Swank is not running.
-- :CommonLispStart owns loading and connecting instead.
M['on-load'] = nil

return M
