-- End-to-end: walks a chain of popups through each fixture project with a real
-- language server. Languages whose server isn't installed are skipped.
--   nvim --headless --clean -u NONE -l tests/e2e.lua
--   REAL_CONFIG=1 nvim --headless -c "luafile tests/e2e.lua"   (inside your own config)
-- Environment variables: see tests/helpers.lua.
local H = dofile(vim.fn.getcwd() .. "/tests/helpers.lua")
local log = H.log

-- Each chain: start file, then { pattern to put the cursor on, text the new popup must show }.
local chains = {
  {
    lang = "python",
    file = "tests/fixtures/projects/python/main.py",
    steps = {
      { [[dispatch = \zsDispatch]], "class Dispatch:" },
      { [[list\[\zsOrderOrDisaster]], "type OrderOrDisaster" },
      { [[\<HalfEatenOrder\>]], "type HalfEatenOrder" },
      { [[list\[\zsSlice]], "type Slice" },
      { [[tuple\[\zsPizza]], "class Pizza:" },
      { [[cheese: \zsCheeseBlend]], "type CheeseBlend" },
      { [[Cheese, \zsGrams]], 'Grams = NewType("Grams", float)' },
    },
  },
  {
    lang = "lua",
    file = "tests/fixtures/projects/lua/drone.lua",
    steps = {
      { [[@param fleet \zsFleet]], "---@alias Fleet table<string, Drone>" },
      { [[table<string, \zsDrone]], "---@field battery Battery" },
      { [[@field battery \zsBattery]], "---@field chemistry Chemistry" },
      { [[@field chemistry \zsChemistry]], '---| "hamster wheel"' },
    },
  },
  {
    lang = "c",
    file = "tests/fixtures/projects/c/oven.c",
    steps = {
      { [[^bool oven_start(Oven \*oven, const \zsRecipe]], "typedef BakeStep Recipe[8];" },
      { [[typedef \zsBakeStep Recipe]], "typedef struct {\n    Setpoint target;" },
      { [[\zsSetpoint target]], "typedef Kelvin Setpoint;" },
      { [[typedef \zsKelvin Setpoint]], "typedef uint16_t Kelvin;" },
    },
  },
  {
    lang = "cpp",
    file = "tests/fixtures/projects/cpp/kitchen.cpp",
    steps = {
      { [[gpc::\zsKitchen kitchen]], "class Kitchen {" },
      { [[Station<\zsToppingTray>]], "using ToppingTray" },
      { [[Tray<\zsTopping, 12>]], "struct Topping {\n    std::string name;\n    Grams amount;\n};" },
      { [[\zsGrams amount]], "using Grams = std::uint32_t;" },
    },
  },
  {
    lang = "typescript",
    file = "tests/fixtures/projects/typescript/orders.ts",
    steps = {
      { [[props: \zsCheckoutProps]], "export type CheckoutProps" },
      { [[Pick<\zsOrder]], "type Order = {" },
      { [[customer: \zsCustomer]], "export interface Customer {" },
      { [[notes?: \zsDeliveryNote]], "type DeliveryNote" },
    },
  },
  {
    lang = "rust",
    file = "tests/fixtures/projects/rust/src/main.rs",
    steps = {
      { [[let dispatcher: \zsDispatcher]], "struct Dispatcher<C: Courier> {" },
      { [[<C: \zsCourier>]], "trait Courier {" },
      { [[-> \zsOutcome;]], "type Outcome" },
      { [[Result<\zsRoute]], "type Route" },
      { [[Vec<\zsCoordinates>]], "struct Coordinates {" },
    },
  },
  {
    lang = "go",
    file = "tests/fixtures/projects/go/main.go",
    steps = {
      { [[inv := \zsInvoice]], "Invoice struct {" },
      { [[\[\]\zsLineItem$]], "LineItem struct {" },
      { [[Price \zsMoney]], "type Money struct {" },
      { [[Amount   \zsCredits]], "type Credits int64" },
    },
  },
}

H.setup()

local function visible_text(win)
  local buf = vim.api.nvim_win_get_buf(win)
  local top, bot = vim.fn.line("w0", win), vim.fn.line("w$", win)
  return vim.api.nvim_buf_get_lines(buf, top - 1, bot, false), top
end

local failures, results = 0, {}
for _, chain in ipairs(chains) do
  local buf = H.open(chain.lang, chain.file, chain.steps[1][1])
  if not buf then
    table.insert(results, ("%-10s skipped (no language server)"):format(chain.lang))
    if H.require_all then
      failures = failures + 1
    end
  else
    local rh = require("rabbithole")
    log(
      ("== %s (%s)"):format(
        chain.lang,
        vim.lsp.get_clients({ bufnr = buf, method = "textDocument/definition" })[1].name
      )
    )
    local ok = true
    for i, step in ipairs(chain.steps) do
      local pattern, want = step[1], step[2]
      if vim.fn.search(pattern, "w") == 0 then
        log("  pattern not found: " .. pattern)
        ok = false
        break
      end
      local t0 = vim.uv.now()
      rh.peek()
      vim.wait(20000, function()
        return rh.depth() == i
      end, 50)
      if rh.depth() ~= i then
        log(("  %d. no popup for %s"):format(i, pattern))
        ok = false
        break
      end
      local lines, top = visible_text(vim.api.nvim_get_current_win())
      local title = vim.api.nvim_win_get_config(0).title
      log(("  %d. %4dms %s"):format(i, vim.uv.now() - t0, title and title[1][1] or ""))
      for n, l in ipairs(lines) do
        log(("       %3d| %s"):format(top + n - 1, l))
      end
      if not table.concat(lines, "\n"):find(want, 1, true) then
        log("     MISSING: " .. want:gsub("\n", "\\n"))
        ok = false
        break
      end
    end
    rh.close_all()
    if ok then
      table.insert(results, ("%-10s ok, %d popups deep"):format(chain.lang, #chain.steps))
    else
      failures = failures + 1
      table.insert(results, ("%-10s FAILED"):format(chain.lang))
    end
  end
end

H.finish(results, failures)
