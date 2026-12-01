-- Finding the type names used inside a definition, for the type map.
--
-- Most grammars mark type names with a `type_identifier` node (C, C++,
-- TypeScript, Rust, Go, Java, ...) and builtin types with their own node
-- (`primitive_type`, `predefined_type`). Python has no such node, so we look
-- at annotations, base classes and alias right-hand sides. Lua types live in
-- LuaCATS comments, which we parse as text.

local M = {}

---@class rabbithole.Ref
---@field name string
---@field line integer 0-based
---@field col integer 0-based byte column
---@field builtin boolean a builtin type: shown as a leaf, never resolved

local builtin_names = {
  python = {
    "int",
    "float",
    "complex",
    "str",
    "bytes",
    "bytearray",
    "bool",
    "list",
    "dict",
    "set",
    "frozenset",
    "tuple",
    "object",
    "type",
    "None",
    "range",
    "memoryview",
  },
  go = {
    "bool",
    "string",
    "int",
    "int8",
    "int16",
    "int32",
    "int64",
    "uint",
    "uint8",
    "uint16",
    "uint32",
    "uint64",
    "uintptr",
    "byte",
    "rune",
    "float32",
    "float64",
    "complex64",
    "complex128",
    "error",
    "any",
    "comparable",
  },
  lua = {
    "nil",
    "any",
    "boolean",
    "string",
    "number",
    "integer",
    "function",
    "table",
    "thread",
    "userdata",
    "lightuserdata",
    "unknown",
    "self",
    "fun",
    "void",
    "true",
    "false",
  },
}
for lang, names in pairs(builtin_names) do
  builtin_names[lang] = {}
  for _, n in ipairs(names) do
    builtin_names[lang][n] = true
  end
end

-- Nodes that are builtin types in every grammar that has them.
local builtin_nodes = {
  primitive_type = true, -- C, C++, Rust
  sized_type_specifier = true, -- C: unsigned long
  predefined_type = true, -- TypeScript: string, number
}

local Collector = {}
Collector.__index = Collector

local function new_collector(lang, def_line, def_col)
  return setmetatable({ lang = lang, def_line = def_line, def_col = def_col, refs = {}, seen = {} }, Collector)
end

function Collector:add(name, line, col, builtin)
  if line == self.def_line and col == self.def_col then
    return -- the definition's own name
  end
  if self.seen[name] then
    return
  end
  self.seen[name] = true
  local names = builtin_names[self.lang]
  table.insert(self.refs, {
    name = name,
    line = line,
    col = col,
    builtin = builtin or (names ~= nil and names[name] == true),
  })
end

---------------------------------------------------------------------------
-- Treesitter languages
---------------------------------------------------------------------------

-- Python: every name inside a type expression.
local function python_type(c, node, buf)
  local t = node:type()
  if t == "identifier" then
    local r, col = node:range()
    c:add(vim.treesitter.get_node_text(node, buf), r, col)
  elseif t == "attribute" then -- typing.Optional: just the last part
    local attr = node:field("attribute")[1]
    if attr then
      local r, col = attr:range()
      c:add(vim.treesitter.get_node_text(attr, buf), r, col)
    end
  elseif t == "keyword_argument" then -- f(name=Value): only the value
    local value = node:field("value")[1]
    if value then
      python_type(c, value, buf)
    end
  elseif t ~= "string" and t ~= "comment" then
    for child in node:iter_children() do
      if child:named() then
        python_type(c, child, buf)
      end
    end
  end
end

local function is_module_level_assignment(node)
  local stmt = node:parent()
  return stmt and stmt:type() == "expression_statement" and stmt:parent() and stmt:parent():type() == "module"
end

local function visit(c, node, buf, first, last)
  local sr, sc, er = node:range()
  if er < first or sr > last then
    return
  end
  local t = node:type()
  if t == "type_identifier" then
    c:add(vim.treesitter.get_node_text(node, buf), sr, sc)
    return
  end
  if builtin_nodes[t] then
    c:add(vim.treesitter.get_node_text(node, buf), sr, sc, true)
    return
  end
  if c.lang == "python" then
    if t == "type" then -- annotations, return types, `type X = ...`
      return python_type(c, node, buf)
    elseif t == "class_definition" then -- base classes
      local bases = node:field("superclasses")[1]
      if bases then
        python_type(c, bases, buf)
      end
    elseif t == "assignment" and is_module_level_assignment(node) then -- X = Union[...]
      local right = node:field("right")[1]
      if right then
        python_type(c, right, buf)
      end
    end
  end
  for child in node:iter_children() do
    if child:named() then
      visit(c, child, buf, first, last)
    end
  end
end

---------------------------------------------------------------------------
-- LuaCATS annotations (---@class, ---@field, ---@alias, ...)
---------------------------------------------------------------------------

-- The type expression starting at byte `i` (1-based) of `s`: up to the first
-- whitespace outside brackets, except around `|` unions.
local function cut_type(s, i)
  i = s:find("%S", i)
  if not i then
    return nil
  end
  local depth, j = 0, i
  while j <= #s do
    local ch = s:sub(j, j)
    if ch == '"' or ch == "'" then -- skip string literals, spaces and all
      j = s:find(ch, j + 1, true) or #s
    elseif ch:match("[%(%[{<]") then
      depth = depth + 1
    elseif ch:match("[%)%]}>]") then
      depth = depth - 1
    elseif ch:match("%s") and depth <= 0 then
      local next_char = s:match("^%s*(.)", j)
      local prev_char = s:sub(1, j - 1):match("(%S)%s*$")
      if next_char ~= "|" and prev_char ~= "|" then
        break
      end
    end
    j = j + 1
  end
  return s:sub(i, j - 1), i
end

-- Every type name in a LuaCATS type expression that starts at byte `start`.
local function scan_lua_type(c, line_nr, expr, start)
  -- Blank out strings so their contents aren't read as names.
  expr = expr
    :gsub('"[^"]*"', function(m)
      return (" "):rep(#m)
    end)
    :gsub("'[^']*'", function(m)
      return (" "):rep(#m)
    end)
  for pos, name in expr:gmatch("()([%a_][%w_%.]*)") do
    local after = expr:sub(pos + #name):match("^%s*(.)")
    local before = expr:sub(1, pos - 1):match("(%S)%s*$")
    local is_key = after == ":" and (before == "{" or before == "," or before == "(")
    if not is_key then
      c:add(name, line_nr, start + pos - 2)
    end
  end
end

local function lua_annotations(c, buf, first, last)
  local lines = vim.api.nvim_buf_get_lines(buf, first, last + 1, false)
  for offset, line in ipairs(lines) do
    local nr = first + offset - 1
    local body = line:match("^%s*%-%-%-()")
    if body then
      local bar = line:match("^%s*|()", body) -- ---| "a" (alias continuation)
      local tag, after_tag = line:match("^%s*@(%w+)()", body)
      local expr, start
      if bar then
        expr, start = cut_type(line:gsub("#.*$", ""), bar)
      elseif tag == "class" then
        local parents = line:match("^%s*[%w_%.]+%s*:()", after_tag)
        if parents then
          expr, start = line:sub(parents):gsub("#.*$", ""), parents
        end
      elseif tag == "alias" then
        local rest = line:match("^%s*[%w_%.]+()", after_tag)
        if rest then
          expr, start = cut_type(line, rest)
        end
      elseif tag == "field" then
        local rest = line:match("^%s*", after_tag) and after_tag
        rest = line:match("^%s*public%s+()", rest)
          or line:match("^%s*private%s+()", rest)
          or line:match("^%s*protected%s+()", rest)
          or line:match("^%s*package%s+()", rest)
          or rest
        rest = line:match("^%s*%b[]%??()", rest) or line:match("^%s*[%w_]+%??()", rest)
        if rest then
          expr, start = cut_type(line, rest)
        end
      elseif tag == "param" then
        local rest = line:match("^%s*[%w_%.]+%??()", after_tag) or line:match("^%s*%.%.%.()", after_tag)
        if rest then
          expr, start = cut_type(line, rest)
        end
      elseif tag == "return" or tag == "type" then
        expr, start = cut_type(line, after_tag)
      end
      if expr and start then
        scan_lua_type(c, nr, expr, start)
      end
    end
  end
end

---------------------------------------------------------------------------

--- Type names used between lines `first` and `last` of `buf` (0-based,
--- inclusive), in order of first appearance, each name once. The name at
--- (def_line, def_col) is the definition itself and is skipped.
---@return rabbithole.Ref[]
function M.collect(buf, first, last, def_line, def_col)
  local ft = vim.bo[buf].filetype
  local lang = vim.treesitter.language.get_lang(ft) or ft
  local c = new_collector(lang, def_line, def_col)
  if lang == "lua" then
    lua_annotations(c, buf, first, last)
    return c.refs
  end
  local ok, parser = pcall(vim.treesitter.get_parser, buf)
  if not ok or not parser then
    return c.refs
  end
  local tree = parser:parse()[1]
  if tree then
    visit(c, tree:root(), buf, first, last)
  end
  return c.refs
end

return M
