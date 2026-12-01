-- End-to-end: opens the type map on a type in each fixture project with a real
-- language server, expands everything, and checks the tree.
--   RABBITHOLE_PARSERS=.parsers nvim --headless --clean -u NONE -l tests/map.lua
--   REAL_CONFIG=1 nvim --headless -c "luafile tests/map.lua"   (inside your own config)
-- Environment variables: see tests/helpers.lua.
local H = dofile(vim.fn.getcwd() .. "/tests/helpers.lua")
local log = H.log

-- Paths are names from the root down, separated by " > ". A trailing
-- [builtin], [external] or [cycle] also checks the last node's kind.
local cases = {
  {
    lang = "python",
    file = "tests/fixtures/projects/python/main.py",
    start = [[dispatch = \zsDispatch]],
    initial = {
      "Dispatch > Galaxy > StarSystem",
      "Dispatch > list [builtin]",
      "Dispatch > OrderOrDisaster > HalfEatenOrder",
    },
    deep = {
      -- Pizza is expanded where it first appears (under Courier, level 2) ...
      "Dispatch > Courier > Pizza > CheeseBlend > Grams > float [builtin]",
      -- ... and only listed further down.
      "Dispatch > OrderOrDisaster > HalfEatenOrder > Slice > Pizza",
      "Dispatch > Galaxy > StarSystem > Star > SpectralClass",
      "Dispatch > Galaxy > StarSystem > Star > NamedTuple [external]",
      "Dispatch > Courier > DeliveryReceipt > Courier [cycle]",
    },
    absent = { "Dispatch > OrderOrDisaster > HalfEatenOrder > Slice > Pizza > CheeseBlend" },
    interact = "Galaxy",
  },
  {
    lang = "lua",
    file = "tests/fixtures/projects/lua/drone.lua",
    start = [[@param fleet \zsFleet]],
    initial = { "Fleet > Drone > Battery", "Fleet > table [builtin]" },
    deep = {
      "Fleet > Drone > Battery > Chemistry",
      "Fleet > Drone > FlightPlan > Waypoint > Altitude > number [builtin]",
    },
    absent = {},
  },
  {
    lang = "c",
    file = "tests/fixtures/projects/c/oven.c",
    start = [[^\s*\zsOven oven]],
    initial = { "Oven > Recipe > BakeStep", "Oven > char [builtin]" },
    deep = { "Oven > Kelvin > uint16_t [builtin]", "Oven > Recipe > BakeStep > Setpoint > Kelvin" },
    absent = {
      "Oven > Oven", -- `struct Oven *backup` points back inside the definition
      "Oven > Recipe > BakeStep > Setpoint > Kelvin > uint16_t", -- Kelvin is expanded above
    },
  },
  {
    lang = "cpp",
    file = "tests/fixtures/projects/cpp/kitchen.cpp",
    start = [[gpc::\zsKitchen kitchen]],
    initial = { "Kitchen > ToppingTray > Topping", "Kitchen > Station" },
    deep = { "Kitchen > ToppingTray > Topping > Grams > uint32_t [external]" },
    absent = { "Kitchen > Station > Item" }, -- template parameter
  },
  {
    lang = "typescript",
    file = "tests/fixtures/projects/typescript/orders.ts",
    start = [[props: \zsCheckoutProps]],
    initial = { "CheckoutProps > Order > Customer", "CheckoutProps > Pick [external]" },
    deep = {
      "CheckoutProps > Order > Customer > DeliveryNote",
      "CheckoutProps > Order > Customer > Customer [cycle]",
      "CheckoutProps > Order > OrderLine > Size",
    },
    absent = { "CheckoutProps > Draft > T" }, -- type parameter
  },
  {
    lang = "rust",
    file = "tests/fixtures/projects/rust/src/main.rs",
    start = [[let dispatcher: \zsDispatcher]],
    initial = { "Dispatcher > Courier > Outcome", "Dispatcher > HashMap [external]" },
    deep = {
      "Dispatcher > Courier > Coordinates > LightYears > f64 [builtin]",
      "Dispatcher > Courier > Outcome > Route > Coordinates", -- expanded above, under Courier
    },
    absent = { "Dispatcher > C" }, -- type parameter
  },
  {
    lang = "go",
    file = "tests/fixtures/projects/go/main.go",
    start = [[inv := \zsInvoice]],
    initial = { "Invoice > LineItem > Money" },
    deep = { "Invoice > LineItem > Money > Credits > int64 [builtin]", "Invoice > Discount > int [builtin]" },
    absent = {},
  },
}

H.setup()
local rh = require("rabbithole")
local map = require("rabbithole.map")

local function settled()
  local root = map.root()
  if not root or not root.expanded then
    return false
  end
  local busy = false
  local function walk(n)
    busy = busy or n.loading
    for _, c in ipairs(n.children or {}) do
      walk(c)
    end
  end
  walk(root)
  return not busy
end

local function find(path)
  local names = vim.split(path, " > ", { plain = true })
  local kind = names[#names]:match("%[(%w+)%]$")
  names[#names] = names[#names]:gsub("%s*%[%w+%]$", "")
  local node = map.root()
  if not node or node.name ~= names[1] then
    return nil
  end
  for i = 2, #names do
    local next_node
    for _, c in ipairs(node.children or {}) do
      if c.name == names[i] then
        next_node = c
        break
      end
    end
    if not next_node then
      return nil
    end
    node = next_node
  end
  if kind and node.kind ~= kind then
    return nil, ("is %s, not %s"):format(node.kind, kind)
  end
  return node
end

local function map_text()
  local buf = vim.api.nvim_get_current_buf()
  return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
end

local failures, results = 0, {}
for _, case in ipairs(cases) do
  local buf = H.open(case.lang, case.file, case.start)
  if not buf then
    table.insert(results, ("%-10s skipped (no language server)"):format(case.lang))
    if H.require_all then
      failures = failures + 1
    end
  else
    log(("== %s"):format(case.lang))
    local origin = vim.api.nvim_get_current_win()
    local ok = true
    local function check(paths, should_exist)
      for _, path in ipairs(paths) do
        local node, why = find(path)
        if (node ~= nil) ~= should_exist then
          ok = false
          log(
            ("  %s: %s%s"):format(should_exist and "MISSING" or "UNEXPECTED", path, why and (" (" .. why .. ")") or "")
          )
        end
      end
    end

    vim.fn.search(case.start, "w")
    local t0 = vim.uv.now()
    rh.map()
    vim.wait(30000, settled, 50)
    log(("  opened in %dms"):format(vim.uv.now() - t0))
    check(case.initial, true)

    t0 = vim.uv.now()
    vim.api.nvim_feedkeys("E", "x", false)
    vim.wait(90000, settled, 50)
    log(("  expanded everything in %dms:"):format(vim.uv.now() - t0))
    for _, line in ipairs(map_text()) do
      log("    " .. line)
    end
    check(case.deep, true)
    check(case.absent, false)

    if case.interact then
      -- h collapses, l expands again, l on an expanded node moves to its first child.
      local map_win = vim.api.nvim_get_current_win()
      vim.api.nvim_win_set_cursor(map_win, { 1, 0 })
      local full = vim.api.nvim_buf_line_count(0)
      vim.api.nvim_feedkeys("h", "x", false)
      local collapsed = vim.api.nvim_buf_line_count(0)
      vim.api.nvim_feedkeys("l", "x", false)
      vim.wait(2000, settled, 20)
      local reexpanded = vim.api.nvim_buf_line_count(0)
      vim.api.nvim_feedkeys("l", "x", false)
      local moved = vim.api.nvim_win_get_cursor(map_win)[1]
      local hl_ok = collapsed == 1 and reexpanded == full and moved == 2
      log(
        ("  keys: h collapses %s, l expands %s, l moves to child %s"):format(
          collapsed == 1 and "ok" or "FAIL",
          reexpanded == full and "ok" or "FAIL",
          moved == 2 and "ok" or "FAIL"
        )
      )
      ok = ok and hl_ok

      -- <CR> on a node opens a popup; q returns to the map; q closes the map.
      local line = vim.fn.search([[\<]] .. case.interact .. [[\>]], "w")
      vim.api.nvim_feedkeys(vim.keycode("<CR>"), "x", false)
      vim.wait(5000, function()
        return rh.depth() == 1
      end, 20)
      local popup_ok = rh.depth() == 1 and line > 0
      vim.api.nvim_feedkeys("q", "x", false)
      vim.wait(500)
      local back_ok = vim.api.nvim_get_current_win() == map_win
      vim.api.nvim_feedkeys("q", "x", false)
      vim.wait(200)
      local closed_ok = map.root() == nil and vim.api.nvim_get_current_win() == origin
      log(
        ("  keys: <CR> opens popup %s, q back to map %s, q closes map %s"):format(
          popup_ok and "ok" or "FAIL",
          back_ok and "ok" or "FAIL",
          closed_ok and "ok" or "FAIL"
        )
      )
      ok = ok and popup_ok and back_ok and closed_ok
    end

    map.close()
    if ok then
      table.insert(results, ("%-10s ok"):format(case.lang))
    else
      failures = failures + 1
      table.insert(results, ("%-10s FAILED"):format(case.lang))
    end
  end
end

H.finish(results, failures)
