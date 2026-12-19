-- fuel_test.lua: drives the Simple Fuel menu with injected keys and checks the results.
-- Needs --gtav_scripts_test=true, fuel.lua in scripts/ and lib/fuel_shared.lua in scripts/lib/.
-- Run it on its own (not together with zombies_test.lua / speedo_test.lua). Logs PASS/FAIL lines.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)

local F = require("fuel_shared")
local Menu = require("menu")

local fails = 0
local function check(name, ok, detail)
  if not ok then fails = fails + 1 end
  log((ok and "PASS " or "FAIL ") .. name .. (detail ~= nil and (": " .. tostring(detail)) or ""))
  return ok
end
local function press(k, times)
  for _ = 1, times or 1 do
    key.inject(k, true) wait(0) wait(0)
    key.inject(k, false) wait(120)
  end
end
local function goto_item(m, n)
  local guard = 0
  while m.index ~= n and guard < 40 do
    press(m.index < n and "Down" or "Up")
    guard = guard + 1
  end
  return m.index == n
end
local function wait_for(cond, ms)
  local t0 = game.time()
  while game.time() - t0 < ms do
    if cond() then return true end
    wait(100)
  end
  return cond()
end
local function me() return N.PLAYER_PED_ID() end
local function open_menu()
  if Menu.Active() ~= "fuel" then press(F.settings.menu_key) end
  return Menu.Active() == "fuel"
end
local function close_menu()
  if Menu.Active() == "fuel" then press(F.settings.menu_key) end
end
-- Main menu items (fuel.lua): 1 Mod enabled, 2 Refuel here, 3 Refuel with jerry can, 4 Fuel time,
-- 5 Refueling, 6 Navigation, 7 Money, 8 Low fuel, 9 Fuel bar, 10 Stations, 11 Touch button.
local function menu_action(n, sub_n)
  open_menu()
  goto_item(F.menus.main, n)
  press("Return")
  if sub_n then
    goto_item(F.menus.stations, sub_n)
    press("Return")
    press("Backspace")
  end
  close_menu()
end

wait(8000)
if not check("fuel.lua is running (lib/fuel_shared.lua shared state)", F.menus ~= nil and F.vehicles ~= nil) then
  log("fuel test aborted")
  return
end
check("mod enabled", F.settings.enabled == true)
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), true)

-- 1. A car with the player in it gets a fuel entry.
local model = joaat("blista")
N.REQUEST_MODEL(model)
local t0 = game.time()
while not Nb.HAS_MODEL_LOADED(model) and game.time() - t0 < 5000 do wait(0) end
local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 5.0, 0.0)
local car = N.CREATE_VEHICLE(model, x, y, z, Nf.GET_ENTITY_HEADING(me()), false, false)
N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
if not check("test car created", car ~= 0, car) then return end
N.SET_VEHICLE_ON_GROUND_PROPERLY(car)
N.SET_PED_INTO_VEHICLE(me(), car, -1)
check("fuel entry for the car", wait_for(function() return F.current == car and F.vehicles[car] ~= nil end, 3000), F.current)
local e = F.vehicles[car]
if not e then log("fuel test aborted") return end
check("fuel level in (0, 1]", e.level > 0 and e.level <= 1.0, e.level)

-- 2. Consumption while the engine runs.
e.level = 0.5
N.SET_VEHICLE_ENGINE_ON(car, true, true)
wait(3000)
check("fuel drains with the engine running", e.level < 0.5, string.format("%.5f", e.level))

-- 3. Empty tank kills the engine and keeps it off.
e.level = 0.0
wait(1000)
check("empty tank: marked empty", e.empty == true)
check("empty tank: engine off", not Nb.GET_IS_VEHICLE_ENGINE_RUNNING(car))
N.SET_VEHICLE_ENGINE_ON(car, true, true)
wait(800)
check("empty tank: engine won't restart", not Nb.GET_IS_VEHICLE_ENGINE_RUNNING(car))

-- 4. Station created here from the menu, then "Refuel here".
local n0 = #F.stations
menu_action(10, 1)
check("station created from the menu", #F.stations == n0 + 1, n0 .. " -> " .. #F.stations)
local cash0 = F.get_cash and F.get_cash() or 0
menu_action(2)
check("refuelled at the station within 20 s", wait_for(function() return e.level > 0.98 end, 20000), string.format("%.3f", e.level))
check("no longer empty", e.empty == false)
N.SET_VEHICLE_ENGINE_ON(car, true, true)
check("engine starts again", wait_for(function() return Nb.GET_IS_VEHICLE_ENGINE_RUNNING(car) end, 3000))
if F.settings.pay and F.get_cash then
  local cash1 = F.get_cash()
  check("paid for fuel", cash1 < cash0 or cash0 == 0, cash0 .. " -> " .. cash1)
end
menu_action(10, 2)
check("station removed from the menu", #F.stations == n0, #F.stations)

-- 5. Jerry can on foot, facing the car.
N.TASK_LEAVE_VEHICLE(me(), car, 16)
wait_for(function() return not Nb.IS_PED_IN_ANY_VEHICLE(me(), false) end, 4000)
wait(500)
local cx, cy, cz = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(car, -2.3, 0.0, 0.0)
N.SET_ENTITY_COORDS(me(), cx, cy, cz, false, false, false, false)
local vx, vy = Nv.GET_ENTITY_COORDS(car, true)
N.SET_ENTITY_HEADING(me(), math.deg(math.atan(-(vx - cx), vy - cy)) + 0.0)
local can = joaat("WEAPON_PETROLCAN")
N.GIVE_WEAPON_TO_PED(me(), can, 4500, false, true)
N.SET_CURRENT_PED_WEAPON(me(), can, true)
N.SET_PED_AMMO(me(), can, 4500)
wait(1000)
e = F.vehicles[car] or e
e.level = 0.1
menu_action(3)
wait(1000)
check("jerry can adds fuel", wait_for(function() return e.level > 0.15 end, 15000), string.format("%.3f", e.level))
wait(3000)
check("jerry can ammo used", N.GET_AMMO_IN_PED_WEAPON(me(), can) < 4500, N.GET_AMMO_IN_PED_WEAPON(me(), can))

-- cleanup
N.SET_ENTITY_AS_MISSION_ENTITY(car, true, true)
N.DELETE_ENTITY(native.ref(car))
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), false)
log(string.format("fuel test done: %d failure(s)", fails))
