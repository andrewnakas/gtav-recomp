-- vehicle_test.lua: drives Vehicle Controls with injected keys and checks what each control does.
-- Needs --gtav_scripts_test=true and the vehicle folder in scripts/. Logs PASS/FAIL lines.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)

local Menu = require("menu")
local V = require("vehicle_shared")
local failures = 0
local function check(name, ok, detail)
  if not ok then failures = failures + 1 end
  log((ok and "PASS " or "FAIL ") .. name .. (detail ~= nil and (": " .. tostring(detail)) or ""))
end
local function press(k) key.inject(k, true) wait(0) wait(0) key.inject(k, false) wait(150) end
local function wait_until(f, ms)
  local t0 = game.time()
  while game.time() - t0 < ms do if f() then return true end wait(50) end
  return f()
end
local function me() return N.PLAYER_PED_ID() end

wait(3000)
check("vehicle controls are running", V.menus ~= nil and V.state ~= nil)
if not V.menus then log("vehicle test done: 1 failure(s)") return end

local used = {"SET_VEHICLE_INDICATOR_LIGHTS", "SET_PED_CONFIG_FLAG", "GET_PED_CONFIG_FLAG", "SET_VEHICLE_ENGINE_ON",
  "GET_IS_VEHICLE_ENGINE_RUNNING", "SET_VEHICLE_FORWARD_SPEED", "GET_ENTITY_SPEED", "SET_VEHICLE_DOOR_OPEN",
  "SET_VEHICLE_DOOR_SHUT", "GET_VEHICLE_DOOR_ANGLE_RATIO", "ROLL_DOWN_WINDOW", "ROLL_UP_WINDOW",
  "SET_VEHICLE_INTERIORLIGHT", "SET_VEHICLE_LIGHTS", "SET_VEHICLE_FULLBEAM", "IS_VEHICLE_A_CONVERTIBLE",
  "GET_CONVERTIBLE_ROOF_STATE", "LOWER_CONVERTIBLE_ROOF", "RAISE_CONVERTIBLE_ROOF", "SET_VEH_RADIO_STATION",
  "IS_ENTITY_IN_AIR", "PLAY_SOUND_FRONTEND"}
local missing = {}
for _, n in ipairs(used) do if not native.exists(n) then missing[#missing + 1] = n end end
check("every command Vehicle Controls uses exists", #missing == 0, table.concat(missing, " "))

-- A car on a straight stretch, the player driving.
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), true)
local model = joaat("BLISTA")
N.REQUEST_MODEL(model)
wait_until(function() return Nb.HAS_MODEL_LOADED(model) end, 5000)
local x, y, z = Nv.GET_ENTITY_COORDS(me(), true)
local car = N.CREATE_VEHICLE(model, x + 4.0, y, z, 0.0, false, false)
N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
N.SET_PED_INTO_VEHICLE(me(), car, -1)
check("in the test car", wait_until(function() return Nb.IS_PED_IN_VEHICLE(me(), car, false) end, 3000))
wait(500)

-- Indicators: on, off again with the same key, hazards, and auto-cancel after a turn.
press(V.config.left_key)
check("left indicator on", V.state.indicator == "left", V.state.indicator)
press(V.config.left_key)
check("the same key turns it off", V.state.indicator == nil, V.state.indicator)
press(V.config.hazard_key)
check("hazards on", V.state.indicator == "hazard", V.state.indicator)
press(V.config.hazard_key)
press(V.config.right_key)
local h = Nf.GET_ENTITY_HEADING(car)
N.SET_ENTITY_HEADING(car, (h - 90.0) % 360)  -- a right turn
check("the indicator turns itself off after the turn", wait_until(function() return V.state.indicator == nil end, 2000),
  V.state.indicator)

-- Seatbelt: the windscreen flag follows it, and it is remembered.
local was = V.state.belt
press(V.config.belt_key)
check("seatbelt key toggles it", V.state.belt == not was)
wait(100)
check("unbuckled: can go through the windscreen", (not V.state.belt) == Nb.GET_PED_CONFIG_FLAG(me(), 32, true),
  tostring(Nb.GET_PED_CONFIG_FLAG(me(), 32, true)))
if V.state.belt ~= true then press(V.config.belt_key) end
wait(100)
check("buckled: stays in the seat", Nb.GET_PED_CONFIG_FLAG(me(), 32, true) == false)

-- Engine: off stays off, on again.
N.SET_VEHICLE_ENGINE_ON(car, true, true)
wait(500)
press(V.config.engine_key)
wait(1500)
check("engine off", not Nb.GET_IS_VEHICLE_ENGINE_RUNNING(car))
press(V.config.engine_key)
check("engine on again", wait_until(function() return Nb.GET_IS_VEHICLE_ENGINE_RUNNING(car) end, 3000))

-- Cruise control: set at speed, holds it with no throttle, the brake cancels it. On the airport's
-- tarmac: on the save's street the car soon hit something, which cancels cruise as it should.
N.SET_ENTITY_COORDS(car, -1336.0, -3044.0, 13.9, false, false, false, true)
N.SET_ENTITY_HEADING(car, 150.0)
wait(4000)
N.SET_VEHICLE_ON_GROUND_PROPERLY(car)
wait(500)
-- (Right after the engine restarts a single speed set can be lost: set it until the car moves.)
local moving = wait_until(function()
  N.SET_VEHICLE_FORWARD_SPEED(car, 20.0)
  return Nf.GET_ENTITY_SPEED(car) > 15.0
end, 3000)
press(V.config.cruise_key)
check("cruise control set", V.state.cruise ~= nil and V.state.cruise > 15.0,
  string.format("%s (car at %.1f m/s, moving %s)", tostring(V.state.cruise), Nf.GET_ENTITY_SPEED(car), tostring(moving)))
wait(3000)
local held = Nf.GET_ENTITY_SPEED(car)
check("cruise holds the speed with no throttle", V.state.cruise ~= nil and held > 0.9 * V.state.cruise,
  string.format("%.1f of %.1f m/s", held, V.state.cruise or 0))
press(V.config.cruise_key)
check("cruise control off", V.state.cruise == nil)
N.SET_VEHICLE_FORWARD_SPEED(car, 0.0)
wait(1000)

-- Doors through the menu: open the front left door, then close it.
local function menu_choose(path)
  if Menu.Active() ~= "vehicle" then press(V.config.menu_key) end
  local m = V.menus.main
  for _, label in ipairs(path) do
    for i, it in ipairs(m.items) do
      if it.label == label then
        local guard = 0
        while m.index ~= i and guard < 40 do press(m.index < i and "Down" or "Up") guard = guard + 1 end
        press("Return")
        if it.kind == "submenu" then m = it.sub end
        break
      end
    end
  end
  for _ = 1, 5 do if Menu.Active() == "vehicle" then press(V.config.menu_key) wait(100) end end
end
menu_choose({"Doors and windows", "Front left door"})
check("front left door opens from the menu", wait_until(function() return Nf.GET_VEHICLE_DOOR_ANGLE_RATIO(car, 0) > 0.1 end, 2000),
  Nf.GET_VEHICLE_DOOR_ANGLE_RATIO(car, 0))
menu_choose({"Doors and windows", "Close all doors"})
check("close all doors", wait_until(function() return Nf.GET_VEHICLE_DOOR_ANGLE_RATIO(car, 0) < 0.05 end, 3000),
  Nf.GET_VEHICLE_DOOR_ANGLE_RATIO(car, 0))
menu_choose({"Lights and more", "Radio off"})
check("menu actions run without errors", true)

N.TASK_LEAVE_VEHICLE(me(), car, 16)
wait(2000)
N.DELETE_VEHICLE(native.ref(car))
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), false)
log("vehicle test done: " .. failures .. " failure(s)")
