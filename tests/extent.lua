-- Checks which lines Rabbithole shows for a definition, per language.
-- Needs treesitter parsers; languages whose parser is missing are skipped.
--   nvim --headless --clean -u NONE -l tests/extent.lua
-- Extra parser directories can be added with RABBITHOLE_PARSERS=dir1:dir2
-- (each containing parser/<lang>.so).
-- RABBITHOLE_REQUIRE_ALL=1 makes a skipped language a failure (for CI).
vim.opt.rtp:prepend(vim.fn.getcwd())
vim.opt.rtp:append(vim.fn.stdpath("data") .. "/site")
for dir in (os.getenv("RABBITHOLE_PARSERS") or ""):gmatch("[^:]+") do
  vim.opt.rtp:append(dir)
end
vim.cmd("filetype on")

local extent = require("rabbithole.extent")

-- { file, cursor pattern (\zs marks the name), expected first line, expected last line }
-- Expected lines are matched as prefixes, ignoring leading whitespace.
local cases = {
  python = {
    { "python/space_pizza/ingredients.py", [[class \zsCheese]], "class Cheese(Enum):", "DARK_MATTER_CHEDDAR" },
    { "python/space_pizza/menu.py", [[class \zsCrust]], "@dataclass(frozen=True)", "stuffed_with: Cheese | None" },
    { "python/space_pizza/menu.py", [[^\zsCrustStyle]], "CrustStyle = Literal[", "]" },
    { "python/space_pizza/ingredients.py", [[type \zsCheeseBlend]], "type CheeseBlend", "type CheeseBlend" },
    { "python/space_pizza/ingredients.py", [[^\zsSecretIngredient]], "# Shh.", "SecretIngredient = NewType" },
    { "python/space_pizza/dispatch.py", [[def \zsplan_route]], "def plan_route", "return sorted" },
    -- The line above ends with a trailing comment; it must not be pulled in.
    { "python/space_pizza/dispatch.py", [[type \zsOrderOrDisaster]], "type OrderOrDisaster", "type OrderOrDisaster" },
  },
  lua = {
    { "lua/drone.lua", [[@alias \zsAltitude]], "---@alias Altitude", "---@alias Altitude" },
    { "lua/drone.lua", [[@alias \zsChemistry]], "---@alias Chemistry", '---| "hamster wheel"' },
    { "lua/drone.lua", [[@class \zsBattery]], "--- Powers the drone.", "---@field chemistry" },
    { "lua/drone.lua", [[@class \zsDrone]], "--- A flying pizza courier.", "local Drone = {}" },
    { "lua/drone.lua", [[function Drone\.\zsnew]], "---@param name string", "end" },
  },
  c = {
    { "c/oven.h", [[} \zsBakeStep;]], "typedef struct {", "} BakeStep;" },
    { "c/oven.h", [[typedef uint16_t \zsKelvin]], "/* Stars are hot.", "typedef uint16_t Kelvin;" },
    { "c/oven.h", [[typedef Kelvin \zsSetpoint]], "typedef Kelvin Setpoint;", "typedef Kelvin Setpoint;" },
    { "c/oven.h", [[} \zsOven;]], "typedef struct Oven {", "} Oven;" },
    { "c/oven.h", [[typedef BakeStep \zsRecipe]], "/* Max 8 steps.", "typedef BakeStep Recipe[8];" },
    { "c/oven.c", [[^bool \zsoven_start]], "bool oven_start(", "}" },
  },
  cpp = {
    { "cpp/kitchen.hpp", [[using \zsGrams]], "using Grams", "using Grams" },
    { "cpp/kitchen.hpp", [[struct \zsTopping]], "/// One topping", "};" },
    { "cpp/kitchen.hpp", [[using \zsTray]], "template <typename T, std::size_t N>", "using Tray" },
    { "cpp/kitchen.hpp", [[class \zsKitchen]], "class Kitchen {", "};" },
    { "cpp/kitchen.hpp", [[enum class \zsArm]], "enum class Arm", "enum class Arm" },
  },
  typescript = {
    { "typescript/orders.ts", [[type \zsHonorific]], "/** How the customer", "export type Honorific" },
    { "typescript/orders.ts", [[type \zsDeliveryNote]], "/** Free text", "type DeliveryNote" },
    { "typescript/orders.ts", [[interface \zsCustomer]], "export interface Customer {", "}" },
    { "typescript/orders.ts", [[enum \zsSize]], "export enum Size {", "}" },
    { "typescript/orders.ts", [[^type \zsOrder ]], "type Order = {", "};" },
    { "typescript/orders.ts", [[class \zsPizzaOven]], "class PizzaOven {", "}" },
    { "typescript/orders.ts", [[\<\zsbake(]], "bake(order: Order)", "}" },
  },
  rust = {
    { "rust/src/main.rs", [[type \zsLightYears]], "/// Distance unit.", "type LightYears" },
    { "rust/src/main.rs", [[struct \zsCoordinates]], "#[derive(Debug, Clone, Copy, PartialEq)]", "}" },
    { "rust/src/main.rs", [[enum \zsMishap]], "/// What can go wrong", "}" },
    { "rust/src/main.rs", [[type \zsOutcome]], "type Outcome", "type Outcome" },
    { "rust/src/main.rs", [[fn \zssend]], "fn send(", "}" },
    { "rust/src/main.rs", [[trait \zsCourier]], "trait Courier {", "}" },
  },
  go = {
    { "go/main.go", [[type \zsCredits]], "// Credits are Galactic Credits.", "type Credits int64" },
    { "go/main.go", [[type \zsMoney]], "type Money struct {", "}" },
    { "go/main.go", [[^\s*\zsInvoice struct]], "Invoice struct {", "}" },
    { "go/main.go", [[^\s*\zsLateDelivery]], "LateDelivery", "LateDelivery" },
    { "go/main.go", [[type \zsPayer]], "// Payer is anything", "}" },
    { "go/main.go", [[) \zsTotal()]], "func (inv Invoice) Total()", "}" },
  },
}

local function log(...)
  io.stdout:write(table.concat(vim.tbl_map(tostring, { ... }), " ") .. "\n")
end

local failures, passed, skipped = 0, 0, {}
local function has_parser(lang)
  local ok, added = pcall(vim.treesitter.language.add, lang)
  return ok and added
end

local langs = vim.tbl_keys(cases)
table.sort(langs)
for _, lang in ipairs(langs) do
  for _, case in ipairs(cases[lang]) do
    local file, pattern, want_first, want_last = unpack(case)
    vim.cmd("edit! tests/fixtures/projects/" .. file)
    local buf = vim.api.nvim_get_current_buf()
    -- The parser this file really uses (e.g. Nvim treats .h as C++).
    local parser_lang = vim.treesitter.language.get_lang(vim.bo[buf].filetype) or vim.bo[buf].filetype
    vim.fn.cursor(1, 1)
    if not has_parser(parser_lang) then
      skipped[parser_lang] = (skipped[parser_lang] or 0) + 1
    elseif vim.fn.search(pattern, "cW") == 0 then
      failures = failures + 1
      log(("FAIL %-10s %s: pattern not found: %s"):format(lang, file, pattern))
    else
      local pos = vim.api.nvim_win_get_cursor(0)
      local s, e = extent.treesitter(buf, pos[1] - 1, pos[2])
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      local got_first = s and vim.trim(lines[s + 1]) or "<nil>"
      local got_last = e and vim.trim(lines[e + 1]) or "<nil>"
      if vim.startswith(got_first, want_first) and vim.startswith(got_last, want_last) then
        passed = passed + 1
      else
        failures = failures + 1
        log(("FAIL %-10s %s"):format(lang, pattern))
        log(("     want  %q .. %q"):format(want_first, want_last))
        log(("     got   %q .. %q  (lines %s-%s)"):format(got_first, got_last, s and s + 1, e and e + 1))
      end
    end
  end
end

-- The fallback without any parser (indentation and bracket matching).
local indent_cases = {
  { "c/oven.h", [[} \zsBakeStep;]], "typedef struct {", "} BakeStep;" },
  { "c/oven.h", [[} \zsOven;]], "typedef struct Oven {", "} Oven;" },
  { "python/space_pizza/menu.py", [[class \zsCrust]], "@dataclass(frozen=True)", "stuffed_with: Cheese | None" },
  { "python/space_pizza/dispatch.py", [[type \zsOrderOrDisaster]], "type OrderOrDisaster", "type OrderOrDisaster" },
  { "rust/src/main.rs", [[struct \zsCoordinates]], "#[derive(Debug, Clone, Copy, PartialEq)]", "}" },
  { "go/main.go", [[type \zsMoney]], "type Money struct {", "}" },
  { "lua/drone.lua", [[function Drone\.\zsnew]], "function Drone.new", "end" },
}
for _, case in ipairs(indent_cases) do
  local file, pattern, want_first, want_last = unpack(case)
  vim.cmd("edit! tests/fixtures/projects/" .. file)
  local buf = vim.api.nvim_get_current_buf()
  vim.fn.cursor(1, 1)
  local found = vim.fn.search(pattern, "cW")
  local s, e
  if found > 0 then
    s, e = extent.indent(buf, found - 1)
  end
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local got_first = s and vim.trim(lines[s + 1]) or "<nil>"
  local got_last = e and vim.trim(lines[e + 1]) or "<nil>"
  if vim.startswith(got_first, want_first) and vim.startswith(got_last, want_last) then
    passed = passed + 1
  else
    failures = failures + 1
    log(("FAIL fallback   %s %s"):format(file, pattern))
    log(("     want  %q .. %q"):format(want_first, want_last))
    log(("     got   %q .. %q"):format(got_first, got_last))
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
