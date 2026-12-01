-- The type map: a tree of everything a type is made of, resolved through the
-- language server, one level at a time or all the way down.
--
--   ▾ Dispatch                          dispatch.py:17
--   ├─ ▸ Galaxy                          cosmos.py:42
--   ├─ ◦ list                            builtin
--   └─ ▾ OrderOrDisaster                 dispatch.py:13
--      ├─ ...

local extent = require("rabbithole.extent")
local lsp = require("rabbithole.lsp")
local refs = require("rabbithole.refs")

local M = {}

local ns = vim.api.nvim_create_namespace("rabbithole.map")

for group, link in pairs({
  RabbitholeMapType = "Type",
  RabbitholeMapLeaf = "Comment",
  RabbitholeMapCycle = "WarningMsg",
  RabbitholeMapIcon = "Special",
  RabbitholeMapGuide = "NonText",
  RabbitholeMapDetail = "Comment",
}) do
  vim.api.nvim_set_hl(0, group, { link = link, default = true })
end

local footer = " l expand · h collapse · E all · ⏎ peek · o open · q close "

local icons = {
  collapsed = "▸",
  expanded = "▾",
  loading = "…",
  empty = "•", -- resolved, made of nothing else (or only builtins)
  external = "◦", -- outside the project: standard library, dependencies
  builtin = "·",
  cycle = "↺",
  unresolved = "?",
}

---@class rabbithole.Node
---@field name string
---@field kind "type"|"external"|"builtin"|"cycle"|"unresolved"
---@field loc rabbithole.Location?
---@field parent rabbithole.Node?
---@field children rabbithole.Node[]?
---@field expanded boolean
---@field loading boolean
---@field duplicate boolean? already expanded higher up in the tree

---@type { buf: integer, win: integer, root: rabbithole.Node, client: vim.lsp.Client, method: string,
---        project: string, origin_win: integer, lines: rabbithole.Node[], count: integer,
---        shown: table<string, rabbithole.Node> }?
local state = nil

local function config()
  return require("rabbithole").config
end

local function loc_key(loc)
  return loc.fname .. ":" .. loc.line
end

local function is_open()
  return state ~= nil and vim.api.nvim_win_is_valid(state.win)
end

---------------------------------------------------------------------------
-- Resolving
---------------------------------------------------------------------------

local function classify(loc)
  return vim.startswith(loc.fname, state.project .. "/") and "type" or "external"
end

local function ancestor_has(node, key)
  while node do
    if node.loc and loc_key(node.loc) == key then
      return true
    end
    node = node.parent
  end
  return false
end

--- Resolve the children of `node` (once), then call `done`.
local function expand(node, done)
  if node.children then
    node.expanded = true
    return done()
  end
  if node.kind ~= "type" or not node.loc then
    return done()
  end
  local ok, err = lsp.load(node.loc)
  if not ok then
    vim.notify("rabbithole: " .. err, vim.log.levels.WARN)
    node.children = {}
    node.expanded = true
    return done()
  end

  local loc = node.loc
  local first, last = extent.get(loc.buf, loc.line, loc.col, loc.target_range)
  local found = refs.collect(loc.buf, first, last, loc.line, loc.col)
  local slots, pending = {}, 0
  node.loading = true

  local function finish()
    node.loading = false
    node.expanded = true
    node.children = {}
    for i = 1, #found do
      local child = slots[i]
      if child then
        child.parent = node
        child.expanded = false
        child.loading = false
        table.insert(node.children, child)
      end
    end
    state.count = state.count + #node.children
    done()
  end

  for i, ref in ipairs(found) do
    if ref.builtin then
      slots[i] = { name = ref.name, kind = "builtin" }
    else
      pending = pending + 1
      lsp.definition(state.client, state.method, loc.buf, ref.line, ref.col, function(child_loc)
        if not child_loc then
          slots[i] = { name = ref.name, kind = "unresolved" }
        elseif child_loc.fname == loc.fname and child_loc.line == loc.line and child_loc.character == loc.character then
          slots[i] = { name = ref.name, kind = "cycle", loc = child_loc } -- the type refers to itself
        elseif child_loc.fname == loc.fname and child_loc.line >= first and child_loc.line <= last then
          slots[i] = false -- defined inside this definition: a type parameter, a nested name
        elseif ancestor_has(node, loc_key(child_loc)) then
          slots[i] = { name = ref.name, kind = "cycle", loc = child_loc }
        else
          slots[i] = { name = ref.name, kind = classify(child_loc), loc = child_loc }
        end
        pending = pending - 1
        if pending == 0 and is_open() then
          finish()
        end
      end)
    end
  end
  if pending == 0 then
    finish()
  end
end

--- Expand `top` and its descendants down to `depth` levels, one level at a
--- time. A type is expanded only where it first appears (shallowest, then
--- leftmost); later appearances are marked `duplicate` and stay collapsed.
--- Calls `on_progress` after each node and `done` at the end.
local function expand_deep(top, depth, on_progress, done)
  local finished = done or function() end
  done = function()
    on_progress() -- draw the last level's "see above" marks
    finished()
  end
  local level = { top }
  local function run(d)
    if d > depth or #level == 0 or not is_open() or state.count >= config().map.max_nodes then
      return done()
    end
    local todo = {}
    for _, n in ipairs(level) do
      if n.kind == "type" then
        local key = loc_key(n.loc)
        local first = state.shown[key]
        if first and first ~= n and n ~= top then
          n.duplicate = true
        else
          state.shown[key] = n
          table.insert(todo, n)
        end
      end
    end
    level = {}
    if #todo == 0 then
      return done()
    end
    local pending = #todo
    for _, n in ipairs(todo) do
      expand(n, function()
        on_progress()
        pending = pending - 1
        if pending == 0 then
          for _, m in ipairs(todo) do
            vim.list_extend(level, m.children or {})
          end
          run(d + 1)
        end
      end)
    end
  end
  run(1)
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local function icon(node)
  if node.kind ~= "type" then
    return icons[node.kind]
  elseif node.loading then
    return icons.loading
  elseif node.expanded then
    return #node.children > 0 and icons.expanded or icons.empty
  end
  return icons.collapsed
end

local function detail(node)
  if node.kind == "builtin" then
    return "builtin"
  elseif node.kind == "unresolved" then
    return "not found"
  elseif node.kind == "cycle" then
    return "cycle"
  end
  local where = ("%s:%d"):format(vim.fn.fnamemodify(node.loc.fname, ":t"), node.loc.line + 1)
  if node.kind == "external" then
    return where .. " (library)"
  elseif node.duplicate and not node.expanded then
    return where .. " (see above)"
  end
  return where
end

local function name_hl(node)
  if node.kind == "type" then
    return "RabbitholeMapType"
  elseif node.kind == "cycle" then
    return "RabbitholeMapCycle"
  end
  return "RabbitholeMapLeaf"
end

local function render()
  if not is_open() then
    return
  end
  local current = state.lines[vim.api.nvim_win_get_cursor(state.win)[1]]

  local rows = {}
  local function walk(node, prefix, last, is_root)
    local guide = is_root and "" or (prefix .. (last and "└─ " or "├─ "))
    table.insert(rows, { node = node, guide = guide })
    if node.expanded and node.children then
      local child_prefix = is_root and "" or (prefix .. (last and "   " or "│  "))
      for i, child in ipairs(node.children) do
        walk(child, child_prefix, i == #node.children, false)
      end
    end
  end
  walk(state.root, "", true, true)

  -- Align the locations in one column.
  local name_width = 0
  for _, row in ipairs(rows) do
    row.head = row.guide .. icon(row.node) .. " " .. row.node.name
    name_width = math.max(name_width, vim.fn.strdisplaywidth(row.head))
  end

  local lines, marks = {}, {}
  state.lines = {}
  for i, row in ipairs(rows) do
    local pad = (" "):rep(name_width - vim.fn.strdisplaywidth(row.head) + 3)
    lines[i] = row.head .. pad .. detail(row.node)
    state.lines[i] = row.node
    local icon_start = #row.guide
    local name_start = icon_start + #icon(row.node) + 1
    local detail_start = name_start + #row.node.name + #pad
    table.insert(marks, { i - 1, 0, icon_start, "RabbitholeMapGuide" })
    table.insert(marks, { i - 1, icon_start, name_start - 1, "RabbitholeMapIcon" })
    table.insert(marks, { i - 1, name_start, name_start + #row.node.name, name_hl(row.node) })
    table.insert(marks, { i - 1, detail_start, #lines[i], "RabbitholeMapDetail" })
  end

  vim.bo[state.buf].modifiable = true
  vim.api.nvim_buf_set_lines(state.buf, 0, -1, false, lines)
  vim.bo[state.buf].modifiable = false
  vim.api.nvim_buf_clear_namespace(state.buf, ns, 0, -1)
  for _, m in ipairs(marks) do
    if m[3] > m[2] then
      vim.api.nvim_buf_set_extmark(state.buf, ns, m[1], m[2], { end_col = m[3], hl_group = m[4] })
    end
  end

  -- Resize to fit, within the screen.
  local width = config().min_width
  if require("rabbithole").border() ~= "none" then
    width = math.max(width, vim.fn.strdisplaywidth(footer)) -- don't cut the key hints
  end
  for _, l in ipairs(lines) do
    width = math.max(width, vim.fn.strdisplaywidth(l) + 1)
  end
  local cfg = vim.api.nvim_win_get_config(state.win)
  local max_rows = vim.o.lines - vim.o.cmdheight - 3 - cfg.row
  width = math.min(width, vim.o.columns - cfg.col - 2)
  local height = math.max(1, math.min(#lines, config().map.max_height, max_rows))
  vim.api.nvim_win_set_config(state.win, { width = width, height = height })

  -- Keep the cursor on the same node.
  for i, node in ipairs(state.lines) do
    if node == current then
      vim.api.nvim_win_set_cursor(state.win, { i, 0 })
      break
    end
  end
end

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------

local function node_at_cursor()
  return state.lines[vim.api.nvim_win_get_cursor(state.win)[1]]
end

local function move_to(node)
  for i, n in ipairs(state.lines) do
    if n == node then
      vim.api.nvim_win_set_cursor(state.win, { i, 0 })
      return
    end
  end
end

local actions = {}

function actions.expand()
  local node = node_at_cursor()
  if node.expanded and node.children and #node.children > 0 then
    return move_to(node.children[1])
  end
  if node.kind == "type" then
    node.duplicate = false
    expand(node, render)
    render() -- show the loading icon
  end
end

function actions.collapse()
  local node = node_at_cursor()
  if node.expanded and node.children and #node.children > 0 then
    node.expanded = false
    render()
  elseif node.parent then
    move_to(node.parent)
  end
end

function actions.expand_all()
  local node = node_at_cursor()
  expand_deep(node, config().map.max_depth, render, function()
    if state and state.count >= config().map.max_nodes then
      vim.notify(("rabbithole: stopped after %d types (map.max_nodes)"):format(state.count), vim.log.levels.INFO)
    end
  end)
end

function actions.peek()
  local node = node_at_cursor()
  if node.loc then
    require("rabbithole").open_location(node.loc)
  end
end

function actions.open()
  local node = node_at_cursor()
  if not node.loc then
    return
  end
  local loc, target = node.loc, state.origin_win
  M.close()
  require("rabbithole").close_all()
  if vim.api.nvim_win_is_valid(target) then
    vim.api.nvim_set_current_win(target)
  end
  if lsp.load(loc) then
    vim.api.nvim_win_set_buf(0, loc.buf)
    vim.bo[loc.buf].buflisted = true
    vim.api.nvim_win_set_cursor(0, { loc.line + 1, loc.col })
  end
end

---------------------------------------------------------------------------

--- Close the map, if it is open.
function M.close()
  if not state then
    return
  end
  local s = state
  state = nil
  if vim.api.nvim_win_is_valid(s.win) then
    vim.api.nvim_win_close(s.win, true)
  end
  if vim.api.nvim_win_is_valid(s.origin_win) and vim.api.nvim_get_current_win() ~= s.origin_win then
    pcall(vim.api.nvim_set_current_win, s.origin_win)
  end
end

--- The node tree, for tests and integrations.
function M.root()
  return state and state.root
end

local function create_window(origin_win, title)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "rabbithole"
  local pos = vim.api.nvim_win_get_cursor(origin_win)
  local sp = vim.fn.screenpos(origin_win, pos[1], pos[2] + 1)
  local border = require("rabbithole").border()
  local opts = {
    relative = "editor",
    row = sp.row,
    col = math.max(sp.col - 1, 0),
    width = config().min_width,
    height = 1,
    border = border,
    zindex = 45, -- below the popups it opens
    style = "minimal",
  }
  if border ~= "none" then
    opts.title = (" 🐇 %s "):format(title)
    opts.title_pos = "left"
    opts.footer = footer
    opts.footer_pos = "right"
  end
  local win = vim.api.nvim_open_win(buf, true, opts)
  vim.wo[win].cursorline = true
  vim.wo[win].wrap = false

  local function map(keys, fn, desc)
    for _, key in ipairs(keys) do
      vim.keymap.set("n", key, fn, { buffer = buf, nowait = true, desc = "rabbithole map: " .. desc })
    end
  end
  map({ "l", "<Right>" }, actions.expand, "expand")
  map({ "h", "<Left>" }, actions.collapse, "collapse / go to parent")
  map({ "E" }, actions.expand_all, "expand everything below")
  local peek_keys = { "<CR>" }
  if require("rabbithole").config.keymap then
    table.insert(peek_keys, require("rabbithole").config.keymap)
  end
  map(peek_keys, actions.peek, "peek in a popup")
  map({ "o" }, actions.open, "open in the window you came from")
  map({ "q", "<Esc>" }, M.close, "close")
  return buf, win
end

--- Open the map for the symbol under the cursor.
function M.open()
  M.close()
  local rabbithole = require("rabbithole")
  local method = rabbithole.config.method
  local buf = vim.api.nvim_get_current_buf()
  local win = vim.api.nvim_get_current_win()
  local client = lsp.client(buf, method)
  if not client then
    vim.notify("rabbithole: no language server supporting " .. method, vim.log.levels.WARN)
    return
  end
  local name = vim.fn.expand("<cword>")
  local pos = vim.api.nvim_win_get_cursor(win)
  lsp.definition(client, method, buf, pos[1] - 1, pos[2], function(loc, err)
    if err then
      return vim.notify("rabbithole: " .. err, vim.log.levels.ERROR)
    elseif not loc then
      return vim.notify("rabbithole: no definition found", vim.log.levels.INFO)
    elseif vim.api.nvim_get_current_win() ~= win then
      return
    end
    local root_dir = client.root_dir or vim.fs.dirname(vim.api.nvim_buf_get_name(buf))
    local map_buf, map_win = create_window(win, name)
    state = {
      buf = map_buf,
      win = map_win,
      client = client,
      method = method,
      project = root_dir,
      origin_win = win,
      lines = {},
      count = 0,
      shown = {}, -- location -> the node where that type is expanded
      root = { name = name, kind = "type", loc = loc, expanded = false, loading = false },
    }
    if not vim.startswith(loc.fname, root_dir .. "/") then
      state.root.kind = "external"
    end
    render()
    expand_deep(state.root, rabbithole.config.map.initial_depth, render)
  end)
end

return M
