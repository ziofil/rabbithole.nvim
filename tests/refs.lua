-- Checks which type names the type map finds inside a definition, per language.
--   RABBITHOLE_PARSERS=.parsers nvim --headless --clean -u NONE -l tests/refs.lua
-- Languages whose parser is missing are skipped (failures with RABBITHOLE_REQUIRE_ALL=1).
vim.opt.rtp:prepend(vim.fn.getcwd())
vim.opt.rtp:append(vim.fn.stdpath("data") .. "/site")
for dir in (os.getenv("RABBITHOLE_PARSERS") or ""):gmatch("[^:]+") do
  vim.opt.rtp:append(dir)
end
vim.cmd("filetype on")

local extent = require("rabbithole.extent")
local refs = require("rabbithole.refs")

-- { file, pattern on the definition's name, expected names in order (* = builtin) }
local cases = {
  python = {
    {
      "python/space_pizza/dispatch.py",
      [[class \zsDispatch]],
      { "Galaxy", "list*", "Courier", "OrderOrDisaster", "Route" },
    },
    { "python/space_pizza/dispatch.py", [[type \zsHalfEatenOrder]], { "tuple*", "Planet", "list*", "Slice" } },
    {
      "python/space_pizza/menu.py",
      [[class \zsPizza]],
      { "str*", "Crust", "Sauce", "CheeseBlend", "list*", "Topping", "SecretIngredient" },
    },
    { "python/space_pizza/ingredients.py", [[^\zsGrams = ]], { "NewType", "float*" } },
    { "python/space_pizza/cosmos.py", [[class \zsStar(]], { "NamedTuple", "str*", "SpectralClass", "float*" } },
  },
  lua = {
    { "lua/drone.lua", [[@class \zsDrone]], { "string*", "Battery", "FlightPlan", "integer*" } },
    { "lua/drone.lua", [[@alias \zsWaypoint]], { "number*", "Altitude" } },
    { "lua/drone.lua", [[@alias \zsChemistry]], {} },
    { "lua/drone.lua", [[@alias \zsFleet]], { "table*", "string*", "Drone" } },
    { "lua/drone.lua", [[function Drone\.\zsnew]], { "string*", "FlightPlan", "Drone" } },
  },
  c = {
    { "c/oven.h", [[} \zsOven;]], { "Oven", "char*", "OvenState", "Kelvin", "Recipe" } },
    { "c/oven.h", [[} \zsBakeStep;]], { "Setpoint", "Millis" } },
    { "c/oven.h", [[typedef uint16_t \zsKelvin]], { "uint16_t*" } },
    { "c/oven.h", [[(\*\zsAlarmHandler)]], { "void*", "Oven", "OvenState" } },
  },
  cpp = {
    { "cpp/kitchen.hpp", [[class \zsKitchen]], { "Station", "ToppingTray", "string" } },
    { "cpp/kitchen.hpp", [[struct \zsTopping]], { "string", "Grams" } },
  },
  typescript = {
    { "typescript/orders.ts", [[interface \zsCustomer]], { "string*", "Honorific", "DeliveryNote", "Customer" } },
    { "typescript/orders.ts", [[type \zsCheckoutProps]], { "Pick", "Order", "Draft" } },
    { "typescript/orders.ts", [[^type \zsOrder ]], { "number*", "Customer", "OrderLine" } },
  },
  rust = {
    { "rust/src/main.rs", [[struct \zsDispatcher]], { "C", "Courier", "HashMap", "String" } },
    { "rust/src/main.rs", [[struct \zsCoordinates]], { "LightYears" } },
    { "rust/src/main.rs", [[enum \zsMishap]], { "u32*", "String" } },
    { "rust/src/main.rs", [[type \zsOutcome]], { "Result", "Route", "Mishap" } },
  },
  go = {
    { "go/main.go", [[^\s*\zsInvoice struct]], { "string*", "LineItem", "Discount" } },
    { "go/main.go", [[type \zsMoney]], { "Credits", "string*" } },
    { "go/main.go", [[type \zsPayer]], { "Invoice", "Money", "error*" } },
  },
}

local function log(...)
  io.stdout:write(table.concat(vim.tbl_map(tostring, { ... }), " ") .. "\n")
end

local passed, failures, skipped = 0, 0, {}
local langs = vim.tbl_keys(cases)
table.sort(langs)
for _, lang in ipairs(langs) do
  for _, case in ipairs(cases[lang]) do
    local file, pattern, want = unpack(case)
    vim.cmd("edit! tests/fixtures/projects/" .. file)
    local buf = vim.api.nvim_get_current_buf()
    local parser_lang = vim.treesitter.language.get_lang(vim.bo[buf].filetype) or vim.bo[buf].filetype
    local has_parser = parser_lang == "lua" or select(2, pcall(vim.treesitter.language.add, parser_lang)) == true
    vim.fn.cursor(1, 1)
    if not has_parser then
      skipped[parser_lang] = (skipped[parser_lang] or 0) + 1
    elseif vim.fn.search(pattern, "cW") == 0 then
      failures = failures + 1
      log(("FAIL %-10s pattern not found: %s"):format(lang, pattern))
    else
      local pos = vim.api.nvim_win_get_cursor(0)
      local line, col = pos[1] - 1, pos[2]
      local s, e = extent.get(buf, line, col)
      local got = {}
      for _, ref in ipairs(refs.collect(buf, s, e, line, col)) do
        table.insert(got, ref.name .. (ref.builtin and "*" or ""))
      end
      if vim.deep_equal(got, want) then
        passed = passed + 1
      else
        failures = failures + 1
        log(("FAIL %-10s %s"):format(lang, pattern))
        log("     want  " .. table.concat(want, ", "))
        log("     got   " .. table.concat(got, ", "))
      end
    end
  end
end

local skip_text = {}
for l, n in pairs(skipped) do
  table.insert(skip_text, ("%s (%d)"):format(l, n))
end
table.sort(skip_text)
if os.getenv("RABBITHOLE_REQUIRE_ALL") and #skip_text > 0 then
  failures = failures + #skip_text
end
log(
  ("%d passed, %d failed%s"):format(
    passed,
    failures,
    #skip_text > 0 and (", skipped for missing parser: " .. table.concat(skip_text, ", ")) or ""
  )
)
vim.cmd(failures == 0 and "qa!" or "cq!")
