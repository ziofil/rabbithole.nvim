-- rabbithole: peek at the definition under the cursor in a stack of
-- cascading floating windows, or see everything a type is made of in a tree.
-- Each popup shows the real source buffer, so LSP works inside it and you can
-- keep going deeper.

local extent = require("rabbithole.extent")
local lsp = require("rabbithole.lsp")

local M = {}

local defaults = {
  keymap = "<leader>k", -- open a popup; false to skip the mapping
  map_keymap = "<leader>K", -- open the type map; false to skip the mapping
  method = "textDocument/definition", -- or "textDocument/typeDefinition"
  close_key = "q", -- close the top popup
  close_all_key = "Q", -- close every popup
  min_width = 40,
  max_width = 100,
  max_height = 20,
  border = nil, -- nil: use 'winborder' if set, otherwise "rounded"
  close_on_leave = true, -- close popups and the map when focus goes to a normal window
  map = {
    initial_depth = 2, -- levels resolved when the map opens
    max_depth = 8, -- how deep `E` (expand all) goes
    max_nodes = 400, -- `E` stops after this many nodes
    max_height = 30,
  },
}

M.config = vim.deepcopy(defaults)

---@type integer[] window ids, bottom of the stack first
local stack = {}
local origin_win ---@type integer?
-- Set while we move focus ourselves, so WinEnter doesn't tear the stack down.
local busy = false
local augroup = vim.api.nvim_create_augroup("Rabbithole", { clear = true })

local function is_popup(win)
  return vim.tbl_contains(stack, win)
end

local function prune()
  stack = vim.tbl_filter(vim.api.nvim_win_is_valid, stack)
end

local function focus_top()
  prune()
  local target = stack[#stack] or origin_win
  if target and vim.api.nvim_win_is_valid(target) then
    vim.api.nvim_set_current_win(target)
  end
  if #stack == 0 then
    origin_win = nil
  end
end

local function with_busy(fn)
  busy = true
  local ok, err = pcall(fn)
  busy = false
  if not ok then
    error(err)
  end
end

--- Number of popups currently open.
function M.depth()
  prune()
  return #stack
end

--- Close the top popup and return to the one below it.
function M.close()
  with_busy(function()
    prune()
    local win = table.remove(stack)
    if win then
      vim.api.nvim_win_close(win, true)
    end
    focus_top()
  end)
end

--- Close every popup and return to the window you started in.
function M.close_all()
  with_busy(function()
    for i = #stack, 1, -1 do
      if vim.api.nvim_win_is_valid(stack[i]) then
        vim.api.nvim_win_close(stack[i], true)
      end
    end
    stack = {}
    focus_top()
  end)
end

--- The border to use for floating windows.
function M.border()
  local border = M.config.border
  if border == nil then
    border = vim.o.winborder ~= "" and vim.o.winborder or "rounded"
  end
  return border
end

---------------------------------------------------------------------------
-- Opening a popup
---------------------------------------------------------------------------

local function clamp(v, lo, hi)
  return math.max(lo, math.min(v, hi))
end

--- Where to put a popup of `height` lines (plus border) so that the cursor
--- line it was opened from stays visible: just below it, or just above it if
--- there is more room there. Works the same from a normal window or a popup.
---@return integer row, integer col, integer height  editor coordinates and the height that fits
local function next_position(height, rows)
  local win = vim.api.nvim_get_current_win()
  local pos = vim.api.nvim_win_get_cursor(win)
  local sp = vim.fn.screenpos(win, pos[1], pos[2] + 1)
  local col = math.max(sp.col - 1, 0)
  -- sp.row is 1-based, so as a 0-based row it is the line under the cursor.
  local below = rows - sp.row -- free lines under the cursor line
  local above = sp.row - 1 -- free lines over it
  if height + 2 <= below or below >= above then
    return sp.row, col, math.max(math.min(height, below - 2), 1)
  end
  height = math.max(math.min(height, above - 2), 1)
  return sp.row - 1 - (height + 2), col, height
end

--- Open a popup showing `loc`, on top of the current stack.
---@param loc rabbithole.Location
function M.open_location(loc)
  local ok, err = lsp.load(loc)
  if not ok then
    vim.notify("rabbithole: " .. err, vim.log.levels.ERROR)
    return
  end
  local buf, line, col = loc.buf, loc.line, loc.col
  vim.bo[buf].buflisted = true
  if #stack == 0 then
    origin_win = vim.api.nvim_get_current_win()
  end

  local s, e = extent.get(buf, line, col, loc.target_range)
  local lines = vim.api.nvim_buf_get_lines(buf, s, e + 1, false)
  local width = M.config.min_width
  for _, l in ipairs(lines) do
    width = math.max(width, vim.fn.strdisplaywidth(l) + 1)
  end

  local cols, rows = vim.o.columns, vim.o.lines - vim.o.cmdheight - 1
  width = math.min(width, M.config.max_width, cols - 2)
  local height = math.min(#lines, M.config.max_height, rows - 2)

  local row, c
  row, c, height = next_position(height, rows)
  -- Keep the popup on screen (+2 accounts for the border).
  row = clamp(row, 0, math.max(rows - height - 2, 0))
  c = clamp(c, 0, math.max(cols - width - 2, 0))

  local border = M.border()
  local win_opts = {
    relative = "editor",
    row = row,
    col = c,
    width = width,
    height = height,
    border = border,
    zindex = 50 + #stack,
    style = "minimal",
  }
  if border ~= "none" then -- Nvim only allows a title on a bordered window
    win_opts.title = (" %s:%d "):format(vim.fn.fnamemodify(loc.fname, ":t"), line + 1)
    if loc.others > 0 then
      win_opts.title = win_opts.title .. ("(+%d more) "):format(loc.others)
    end
    win_opts.title_pos = "left"
  end
  local win
  with_busy(function()
    win = vim.api.nvim_open_win(buf, false, win_opts)
    table.insert(stack, win)
    vim.wo[win].cursorline = true
    vim.wo[win].wrap = false
    vim.wo[win].foldenable = false
    vim.wo[win].scrolloff = 0
    vim.api.nvim_set_current_win(win)
    vim.api.nvim_win_call(win, function()
      vim.fn.winrestview({ topline = s + 1, lnum = line + 1, col = col })
    end)
  end)

  -- Buffer-local mappings that close popups, but act like the normal key
  -- (e.g. `q` for recording a macro) in any window that isn't a popup.
  local function passthrough(key, fn)
    vim.keymap.set("n", key, function()
      if is_popup(vim.api.nvim_get_current_win()) then
        vim.schedule(fn)
        return "<Ignore>"
      end
      return key
    end, { buffer = buf, expr = true, nowait = true, desc = "rabbithole: close popup" })
  end
  if M.config.close_key then
    passthrough(M.config.close_key, M.close)
  end
  if M.config.close_all_key then
    passthrough(M.config.close_all_key, M.close_all)
  end
end

---------------------------------------------------------------------------
-- Autocommands
---------------------------------------------------------------------------

local autocmds_created = false

--- Keeps the stack consistent when windows are closed or left by other means.
--- Runs on the first peek, so the commands work without calling setup().
local function create_autocmds()
  if autocmds_created then
    return
  end
  autocmds_created = true
  vim.api.nvim_clear_autocmds({ group = augroup })

  -- Popup closed by other means (`:q`, `<C-w>c`): drop it and focus the next one.
  vim.api.nvim_create_autocmd("WinClosed", {
    group = augroup,
    callback = function(args)
      local closed = tonumber(args.match)
      if busy or not is_popup(closed) then
        return
      end
      stack = vim.tbl_filter(function(w)
        return w ~= closed
      end, stack)
      busy = true
      vim.schedule(function()
        busy = false
        focus_top()
      end)
    end,
  })

  if M.config.close_on_leave then
    vim.api.nvim_create_autocmd("WinEnter", {
      group = augroup,
      callback = function()
        if busy then
          return
        end
        local win = vim.api.nvim_get_current_win()
        if is_popup(win) or vim.api.nvim_win_get_config(win).relative ~= "" then
          return -- another popup, the map, or some other float (completion, hover...)
        end
        vim.schedule(function()
          if #stack > 0 then
            M.close_all()
          end
          require("rabbithole.map").close()
        end)
      end,
    })
  end
end

---------------------------------------------------------------------------
-- Entry points
---------------------------------------------------------------------------

--- Open a popup with the definition of the symbol under the cursor.
function M.peek()
  create_autocmds()
  local buf = vim.api.nvim_get_current_buf()
  local win = vim.api.nvim_get_current_win()
  local client = lsp.client(buf, M.config.method)
  if not client then
    vim.notify("rabbithole: no language server supporting " .. M.config.method, vim.log.levels.WARN)
    return
  end
  local pos = vim.api.nvim_win_get_cursor(win)
  lsp.definition(client, M.config.method, buf, pos[1] - 1, pos[2], function(loc, err)
    if err then
      vim.notify("rabbithole: " .. err, vim.log.levels.ERROR)
    elseif not loc then
      vim.notify("rabbithole: no definition found", vim.log.levels.INFO)
    elseif vim.api.nvim_get_current_win() == win then -- still where we asked from
      M.open_location(loc)
    end
  end)
end

--- Open the type map for the symbol under the cursor.
function M.map()
  create_autocmds()
  require("rabbithole.map").open()
end

function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", vim.deepcopy(defaults), opts or {})

  if M.config.keymap then
    vim.keymap.set("n", M.config.keymap, M.peek, { desc = "Rabbithole: peek definition" })
  end
  if M.config.map_keymap then
    vim.keymap.set("n", M.config.map_keymap, M.map, { desc = "Rabbithole: type map" })
  end

  autocmds_created = false
  create_autocmds()
end

return M
