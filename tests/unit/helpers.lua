--- Clip - Unit test helpers
--- @module "helpers"
--- @license MIT
--- @copyright 2026 Mickaël Canouil
--- @author Mickaël Canouil
--- @brief Loader, shortcode arguments, `quarto` stand-in and assertions for the unit tests.
--- @description The unit layer starts each test file in the repository root,
--- with `EXTENSION_TEST_ROOT` set to that root.

local M = {}

--- The repository root.
--- @type string
M.root = os.getenv('EXTENSION_TEST_ROOT') or pandoc.system.get_working_directory()

--- The directory of the fixtures.
--- @type string
M.fixtures = pandoc.path.join({ M.root, 'tests', 'fixtures' })

--- Load a fresh copy of a Lua file of the extension.
--- @param name string File name under `_extensions/clip/`
--- @return table module
function M.load(name)
  return dofile(pandoc.path.join({ M.root, '_extensions', 'clip', name }))
end

--- Forget the modules of the extension that are loaded, so that the next
--- load starts with no clip counted and no dependency recorded.
function M.forget()
  local marker = pandoc.path.join({ M.root, '_extensions', 'clip' })
  for name in pairs(package.loaded) do
    if name:sub(1, #marker) == marker then
      package.loaded[name] = nil
    end
  end
end

--- Build keyword arguments as Quarto gives them to a shortcode handler.
--- A key that is not set returns empty `pandoc.Inlines`, not `nil`.
--- @param values table<string, string>|nil
--- @return table kwargs
function M.kwargs(values)
  local kwargs = setmetatable({}, { __index = function() return pandoc.Inlines({}) end })
  for key, value in pairs(values or {}) do
    kwargs[key] = pandoc.Inlines({ pandoc.Str(value) })
  end
  return kwargs
end

--- Build positional arguments as Quarto gives them to a shortcode handler.
--- @param values string[]|nil
--- @return pandoc.List args
function M.args(values)
  local args = pandoc.List()
  for _, value in ipairs(values or {}) do
    args:insert(pandoc.Inlines({ pandoc.Str(value) }))
  end
  return args
end

--- Write a text file, and make its directory first.
--- @param path string
--- @param text string
function M.write(path, text)
  pandoc.system.make_directory(pandoc.path.directory(path), true)
  local file = assert(io.open(path, 'w'))
  file:write(text)
  file:close()
end

--- Let `require` load a module that is named by its absolute path, as it
--- does in a Quarto render. The vendored modules load their siblings that way.
table.insert(package.searchers, function(name)
  local path = name .. '.lua'
  local file = io.open(path, 'r')
  if file == nil then
    return nil
  end
  file:close()
  return function()
    return dofile(path)
  end
end)

--- Build a stand-in for the `quarto` global that records what a writer asks for.
--- @param language table<string, string>|nil The `language` values of the document
--- @return table stub With `resources` and `dependencies`, the recorded calls
function M.quarto_stub(language)
  local stub = { resources = {}, dependencies = {} }
  stub.doc = {
    input_file = pandoc.path.join({ M.fixtures, 'page.qmd' }),
    language = language or {},
    add_resource = function(path)
      stub.resources[#stub.resources + 1] = path
    end,
    add_html_dependency = function(dependency)
      stub.dependencies[#stub.dependencies + 1] = dependency
    end,
  }
  stub.utils = {
    resolve_path = function(path)
      return pandoc.path.join({ M.root, '_extensions', 'clip', path })
    end,
  }
  return stub
end

--- Fail unless the two values are equal.
--- @param actual any
--- @param expected any
--- @param what string
function M.equal(actual, expected, what)
  if actual ~= expected then
    error(string.format('%s: expected %s, got %s', what, tostring(expected), tostring(actual)), 2)
  end
end

--- Fail unless `text` contains `part`, as plain text.
--- @param text any
--- @param part string
--- @param what string
function M.contains(text, part, what)
  if tostring(text):find(part, 1, true) == nil then
    error(string.format('%s: expected "%s" in "%s"', what, part, tostring(text)), 2)
  end
end

--- Fail when `text` contains `part`, as plain text.
--- @param text any
--- @param part string
--- @param what string
function M.lacks(text, part, what)
  if tostring(text):find(part, 1, true) ~= nil then
    error(string.format('%s: did not expect "%s" in "%s"', what, part, tostring(text)), 2)
  end
end

--- Fail unless calling `fn` raises an error that contains each part.
--- @param fn function
--- @param parts string|string[]
--- @param what string
function M.raises(fn, parts, what)
  local ok, err = pcall(fn)
  if ok then
    error(what .. ': expected an error, got none', 2)
  end
  if type(parts) == 'string' then
    parts = { parts }
  end
  for _, part in ipairs(parts) do
    if tostring(err):find(part, 1, true) == nil then
      error(string.format('%s: expected "%s" in the error "%s"', what, part, tostring(err)), 2)
    end
  end
end

return M
