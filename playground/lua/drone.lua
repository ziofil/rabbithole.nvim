-- Galactic Pizza Co. - delivery drone scripting (Lua + LuaCATS annotations)
--
-- QUEST: start on `Fleet` in `launch()` at the bottom and zoom until you
-- find out what a drone's battery is made of. (Par: 4 popups.)

---@alias Altitude number metres above the crust (the planet's, not the pizza's)

---@alias Waypoint { x: number, y: number, alt: Altitude }

---@alias FlightPlan Waypoint[]

---@alias Chemistry
---| "lithium"
---| "plutonium" # extremely fast deliveries, slightly glowing pizzas
---| "hamster wheel" # eco-friendly, union-negotiated breaks

--- Powers the drone. Do not lick.
---@class Battery
---@field charge number 0.0 (empty) .. 1.0 (full)
---@field chemistry Chemistry

--- A flying pizza courier.
---@class Drone
---@field name string
---@field battery Battery
---@field plan FlightPlan
---@field cargo integer pizzas on board
local Drone = {}
Drone.__index = Drone

---@alias Fleet table<string, Drone>

---@param name string
---@param plan FlightPlan
---@return Drone
function Drone.new(name, plan)
  return setmetatable({
    name = name,
    battery = { charge = 1.0, chemistry = "hamster wheel" },
    plan = plan,
    cargo = 3,
  }, Drone)
end

---@param fleet Fleet
local function launch(fleet)
  for name, drone in pairs(fleet) do
    print(("%s takes off with %d pizzas"):format(name, drone.cargo))
  end
end

launch({ zippy = Drone.new("Zippy", { { x = 0, y = 0, alt = 120 } }) })
