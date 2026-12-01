-- Working out which lines make up the definition at a position, for any
-- language. Returns 0-based, end-inclusive line numbers.

local M = {}

-- Nodes that hold a sequence of definitions: the file itself, blocks and
-- bodies, `*_list` nodes (Rust `declaration_list`, C `field_declaration_list`,
-- ...), and C preprocessor conditionals (include guards). A definition is the
-- outermost node *inside* one of these.
local container_names = {
  compound_statement = true, -- C/C++ function bodies
  declarations = true, -- Haskell
}

local function is_container(node)
  if not node:parent() then
    return true -- the root: module, program, source_file, chunk, ...
  end
  local t = node:type()
  return container_names[t]
    or t:find("block") ~= nil
    or t:find("body") ~= nil
    or t:find("_list$") ~= nil
    or t:find("^preproc_if") ~= nil
    or t:find("^preproc_else") ~= nil
    or t:find("^preproc_elif") ~= nil
end

local function is_comment(node)
  return node:type():find("comment") ~= nil
end

-- Things that belong to the definition below them.
local function is_leading(node)
  return is_comment(node) or node:type() == "attribute_item" -- Rust #[derive(...)]
end

-- `b` starts on the line right after `a` ends (no blank line in between).
-- `node` is the first thing on its line (a comment above code, not a
-- trailing comment after the previous statement).
local function starts_line(buf, node)
  local row, col = node:range()
  local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
  return line:sub(1, col):match("^%s*$") ~= nil
end

local function adjacent(a, b)
  local _, _, a_end_row, a_end_col = a:range()
  local b_start_row = b:range()
  if a_end_col == 0 then
    a_end_row = a_end_row - 1
  end
  return b_start_row - a_end_row <= 1
end

-- Annotations that start a new type inside comments (LuaCATS / EmmyLua).
local function starts_type(text)
  return text:match("^%s*%-%-%-?%s*@class%f[%W]")
    or text:match("^%s*%-%-%-?%s*@alias%f[%W]")
    or text:match("^%s*%-%-%-?%s*@enum%f[%W]")
end

local function is_annotation(text)
  return text:match("^%s*%-%-%-?%s*@") ~= nil
end

local function end_line(node)
  local sr, _, er, ec = node:range()
  if ec == 0 and er > sr then
    er = er - 1 -- range ends at column 0 of the following line
  end
  return er
end

--- Treesitter-based extent.
---@return integer? first, integer? last
function M.treesitter(buf, line, col)
  local ok, parser = pcall(vim.treesitter.get_parser, buf)
  if not ok or not parser then
    return nil
  end
  parser:parse()
  local node = vim.treesitter.get_node({ bufnr = buf, pos = { line, col }, ignore_injections = true })
  if not node then
    return nil
  end

  while node:parent() and not is_container(node:parent()) do
    -- Go groups: `type ( A ...; B ... )`, `const ( ... )`. Stop at the one
    -- spec instead of showing the whole group.
    if node:type():find("_spec$") and node:parent():named_child_count() > 1 then
      break
    end
    node = node:parent()
  end
  if not node:parent() then
    return nil -- landed on the root itself
  end

  local first, last = node, node
  local text = function(n)
    return vim.treesitter.get_node_text(n, buf)
  end

  if is_comment(node) then
    -- A type defined in a comment, e.g. `---@class Drone`. Take the
    -- annotation lines that follow, up to the next type, plus the code
    -- right below if the comments run straight into it.
    local next = node:next_named_sibling()
    while next and adjacent(last, next) and is_comment(next) and not starts_type(text(next)) do
      last = next
      next = next:next_named_sibling()
    end
    if next and adjacent(last, next) and not is_comment(next) and text(node):find("@class") then
      last = next
    end
    -- Plain description lines above (not other annotations).
    local prev = first:prev_named_sibling()
    while
      prev
      and adjacent(prev, first)
      and is_comment(prev)
      and starts_line(buf, prev)
      and not is_annotation(text(prev))
    do
      first = prev
      prev = prev:prev_named_sibling()
    end
  else
    local prev = first:prev_named_sibling()
    while prev and adjacent(prev, first) and is_leading(prev) and starts_line(buf, prev) do
      first = prev
      prev = prev:prev_named_sibling()
    end
  end

  return (first:range()), end_line(last)
end

--- Without treesitter: the start line plus every following line that is
--- blank, indented deeper, or closes a block (`)`, `]`, `}`, `end`).
function M.indent(buf, line)
  local lines = vim.api.nvim_buf_get_lines(buf, line, -1, false)
  -- The name comes after the body, as in C's `typedef struct { ... } Name;`:
  -- jump back to the matching opening bracket.
  local closer = lines[1]:match("^%s*([%}%)%]])")
  if closer then
    local open = ({ ["}"] = "{", [")"] = "(", ["]"] = "%[" })[closer]
    local close = closer == "]" and "%]" or closer
    local start = vim.api.nvim_buf_call(buf, function()
      local view = vim.fn.winsaveview()
      vim.fn.cursor(line + 1, #lines[1]:match("^%s*") + 1)
      local pos = vim.fn.searchpairpos(open:gsub("%%", "\\"), "", close:gsub("%%", "\\"), "bnW")
      vim.fn.winrestview(view)
      return pos[1]
    end)
    if start > 0 then
      return start - 1, line
    end
  end
  local base = #(lines[1]:match("^%s*"))
  local last = 1
  for i = 2, #lines do
    local l = lines[i]
    local indent = #(l:match("^%s*"))
    if l:match("^%s*$") then
      -- blank: keep going, but don't count it unless more code follows
    elseif indent > base or l:match("^%s*[%)%]}]") or (indent == base and l:match("^%s*end%f[%W]")) then
      last = i
      if indent == base then
        break -- closing line at our own level ends the definition
      end
    else
      break
    end
  end
  -- Decorators / attributes / annotations directly above.
  local first = line
  while first > 0 do
    local prev = vim.api.nvim_buf_get_lines(buf, first - 1, first, false)[1]
    if (prev:match("^%s*@") or prev:match("^%s*#%[")) and #(prev:match("^%s*")) == base then
      first = first - 1
    else
      break
    end
  end
  return first, line + last - 1
end

--- Best available extent of the definition at (line, col).
---@param lsp_range table? LocationLink.targetRange, if the server sent one
---@return integer first, integer last
function M.get(buf, line, col, lsp_range)
  local s, e = M.treesitter(buf, line, col)
  if s and s <= line and line <= e then
    return s, e
  end
  if lsp_range and lsp_range["end"].line > lsp_range.start.line then
    return lsp_range.start.line, lsp_range["end"].line
  end
  return M.indent(buf, line)
end

return M
