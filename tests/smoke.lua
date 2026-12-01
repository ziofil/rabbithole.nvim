-- Headless smoke test against a real pyright.
-- Run from the repo root:  nvim --headless --clean -u NONE -l tests/smoke.lua
vim.opt.rtp:prepend(vim.fn.getcwd())
vim.g.mapleader = " "
-- RABBITHOLE_TS=1 uses your installed treesitter parsers; otherwise the indent fallback runs.
if os.getenv("RABBITHOLE_TS") then
  vim.opt.rtp:append(vim.fn.stdpath("data") .. "/site")
  for dir in (os.getenv("RABBITHOLE_PARSERS") or ""):gmatch("[^:]+") do
    vim.opt.rtp:append(dir)
  end
end
vim.lsp.config("pyright", {
  cmd = { "pyright-langserver", "--stdio" },
  filetypes = { "python" },
  root_markers = { ".git" },
  -- nvim-lspconfig's defaults; pyright stalls with a project root without them.
  settings = {
    python = { analysis = { autoSearchPaths = true, useLibraryCodeForTypes = true, diagnosticMode = "openFilesOnly" } },
  },
})
vim.lsp.enable("pyright")
vim.cmd("filetype on")

local rh = require("rabbithole")
rh.setup()

local failures = 0
local function log(...)
  io.stdout:write(table.concat(vim.tbl_map(tostring, { ... }), " ") .. "\n")
end
local function check(cond, msg)
  if not cond then
    failures = failures + 1
    log("  FAIL: " .. msg)
  end
end
local function popups()
  local n = 0
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_config(w).relative ~= "" then
      n = n + 1
    end
  end
  return n
end
local function describe()
  local w = vim.api.nvim_get_current_win()
  local c = vim.api.nvim_win_get_config(w)
  local b = vim.api.nvim_win_get_buf(w)
  log(("  popup row=%s col=%s %dx%d title=%s"):format(c.row, c.col, c.width, c.height, vim.inspect(c.title)))
  local top, bot = vim.fn.line("w0", w), vim.fn.line("w$", w)
  for _, l in ipairs(vim.api.nvim_buf_get_lines(b, top - 1, bot, false)) do
    log("   | " .. l)
  end
  return table.concat(vim.api.nvim_buf_get_lines(b, top - 1, bot, false), "\n")
end
local function peek_on(pattern, expect, want_text)
  vim.fn.search(pattern, "w")
  log(">> peek at line " .. vim.fn.line(".") .. ": " .. vim.fn.getline("."))
  rh.peek()
  vim.wait(15000, function()
    return popups() == expect
  end, 50)
  check(popups() == expect, ("expected %d popups, got %d"):format(expect, popups()))
  local text = describe()
  check(text:find(want_text, 1, true), "popup should contain " .. want_text)
end

vim.cmd("edit tests/fixtures/cows.py")
vim.wait(15000, function()
  local c = vim.lsp.get_clients({ bufnr = 0 })[1]
  return c and c.initialized
end, 50)
vim.wait(1000)
local ts_ok, ts_parser = pcall(vim.treesitter.get_parser, 0, "python")
log("treesitter python parser available:", ts_ok and ts_parser ~= nil)

peek_on([[barn: \zsBarn]], 1, "type Barn = dict[str, Herd]")
peek_on([[\<Herd\>]], 2, "list[CowPair],")
peek_on([[\<CowPair\>]], 3, "CowPair = Tuple[Cow, Cow]")
peek_on([[Tuple\[\zsCow]], 4, "@dataclass\nclass Cow:")

log(">> press q")
vim.api.nvim_feedkeys("q", "x", false)
vim.wait(200)
check(popups() == 3, "q should close one popup, have " .. popups())

log(">> close_all")
rh.close_all()
check(popups() == 0, "close_all should close everything")
check(vim.api.nvim_win_get_config(0).relative == "", "focus should return to the normal window")

log(">> q in a normal window still records a macro")
vim.api.nvim_feedkeys("qa", "xt", false)
check(vim.fn.reg_recording() == "a", "q should pass through outside popups")
vim.api.nvim_feedkeys("q", "xt", false)

log(failures == 0 and "ALL OK" or (failures .. " FAILURES"))
vim.cmd(failures == 0 and "qa!" or "cq!")
