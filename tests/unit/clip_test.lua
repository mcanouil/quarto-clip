--- Clip - Unit tests of the shortcode handler
--- @module "clip_test"
--- @license MIT
--- @copyright 2026 Mickaël Canouil
--- @author Mickaël Canouil
--- @brief Tests of the empty result that `clip.lua` returns.
--- @description Each case is a function that passes when it does not raise.

local helpers = require('helpers')
local equal = helpers.equal

local cases = {}

cases['a-block-call-in-error-is-an-empty-list-without-pandoc-null'] = function()
  local stub = helpers.quarto_stub()
  stub.log = { error = function() end }
  local null = pandoc.Null
  quarto = stub
  pandoc.Null = nil -- Quarto 2 has no `pandoc.Null`.
  helpers.forget()
  local ok, result = pcall(function()
    local handler = helpers.load('clip.lua')['clip']
    return handler(helpers.args(), helpers.kwargs(), {}, {}, 'block')
  end)
  quarto = nil
  pandoc.Null = null
  if not ok then
    error(result, 0)
  end
  equal(type(result), 'table', 'type of the result')
  equal(next(result), nil, 'content of the result')
end

return cases
