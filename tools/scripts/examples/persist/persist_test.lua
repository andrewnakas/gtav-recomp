-- persist_test.lua: saves a car with Persistent Vehicles, moves away and back, and checks it comes
-- back as it was. Needs --gtav_scripts_test=true and the persist folder in scripts/.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)

local P = require("persist_shared")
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
check("persistent vehicles is running", P.menus ~= nil)
if not P.menus then log("persist test done: 1 failure(s)") return end
local used = {"GET_VEHICLE_COLOURS", "SET_VEHICLE_COLOURS", "GET_VEHICLE_EXTRA_COLOURS", "GET_VEHICLE_MOD",
  "SET_VEHICLE_MOD", "SET_VEHICLE_MOD_KIT", "IS_TOGGLE_MOD_ON", "TOGGLE_VEHICLE_MOD", "DOES_EXTRA_EXIST",
  "IS_VEHICLE_EXTRA_TURNED_ON", "SET_VEHICLE_EXTRA", "GET_VEHICLE_WINDOW_TINT", "GET_VEHICLE_LIVERY",
  "GET_VEHICLE_WHEEL_TYPE", "GET_VEHICLE_NUMBER_PLATE_TEXT_INDEX", "GET_IS_VEHICLE_PRIMARY_COLOUR_CUSTOM",
  "GET_VEHICLE_CUSTOM_PRIMARY_COLOUR", "SET_ENTITY_AS_MISSION_ENTITY", "ADD_BLIP_FOR_ENTITY",
  "GET_DISPLAY_NAME_FROM_VEHICLE_MODEL", "DOES_TEXT_LABEL_EXIST", "GET_FILENAME_FOR_AUDIO_CONVERSATION",
  "SET_NEW_WAYPOINT", "SET_VEHICLE_HAS_BEEN_OWNED_BY_PLAYER"}
local missing = {}
for _, n in ipairs(used) do if not native.exists(n) then missing[#missing + 1] = n end end
check("every command Persistent Vehicles uses exists", #missing == 0, table.concat(missing, " "))
for _, id in ipairs({table.unpack(P.order)}) do P.forget(id, true) end  -- a clean start

-- A car with a custom colour and plate; save it with the key.
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), true)
local model = joaat("BLISTA")
N.REQUEST_MODEL(model)
wait_until(function() return Nb.HAS_MODEL_LOADED(model) end, 5000)
local x, y, z = Nv.GET_ENTITY_COORDS(me(), true)
local car = N.CREATE_VEHICLE(model, x + 4.0, y, z, 0.0, false, false)
N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
N.SET_VEHICLE_CUSTOM_PRIMARY_COLOUR(car, 10, 200, 30)
N.SET_VEHICLE_NUMBER_PLATE_TEXT(car, "PERSIST1")
N.SET_PED_INTO_VEHICLE(me(), car, -1)
wait_until(function() return Nb.IS_PED_IN_VEHICLE(me(), car, false) end, 3000)
press(P.config.save_key)
check("the save key saves the car", #P.order == 1, #P.order)
local id = P.order[1]
local rec = id and P.cars[id]
check("it has a name and the plate", rec and rec.name and (rec.plate or ""):find("PERSIST1") ~= nil,
  rec and (tostring(rec.name) .. " / " .. tostring(rec.plate)))
-- (storage is per mod, so the test checks the line the mod writes rather than reading its file)
local line = rec and P.encode(rec) or ""
local again = P.decode(line)
check("its saved line holds the plate and colour", line:find("PERSIST1") ~= nil and again and again.cp == "10,200,30", line:sub(1, 120))

-- Its position follows it.
N.TASK_LEAVE_VEHICLE(me(), car, 16)
wait(2000)
local cx, cy, cz = Nv.GET_ENTITY_COORDS(car, true)
N.SET_ENTITY_COORDS(car, cx + 10.0, cy, cz, false, false, false, false)
wait(4000)
check("the saved position follows the car", rec and math.abs(rec.x - (cx + 10.0)) < 3.0,
  rec and string.format("%.1f vs %.1f", rec.x, cx + 10.0))

-- Far away: taken out of the world (still saved). Back: put back, same plate and colour.
local px, py, pz = Nv.GET_ENTITY_COORDS(me(), true)
N.FREEZE_ENTITY_POSITION(me(), true)
N.SET_ENTITY_COORDS(me(), px + 450.0, py, pz + 60.0, false, false, false, false)
check("away: the car is taken away", wait_until(function() return rec.veh == nil end, 5000))
check("away: it is still saved", #P.order == 1)
N.SET_ENTITY_COORDS(me(), px, py, pz, false, false, false, false)
N.FREEZE_ENTITY_POSITION(me(), false)
check("back: the car is put back", wait_until(function() return rec.veh ~= nil and Nb.DOES_ENTITY_EXIST(rec.veh) end, 8000))
local back = rec.veh
if back then
  local r, g, b = native.ref(), native.ref(), native.ref()
  N.GET_VEHICLE_CUSTOM_PRIMARY_COLOUR(back, r, g, b)
  check("back: same colour", r:int() == 10 and g:int() == 200 and b:int() == 30, r:int() .. "," .. g:int() .. "," .. b:int())
  check("back: same plate", (Ns.GET_VEHICLE_NUMBER_PLATE_TEXT(back) or ""):find("PERSIST1") ~= nil, Ns.GET_VEHICLE_NUMBER_PLATE_TEXT(back))
  local bx = Nv.GET_ENTITY_COORDS(back, true)
  check("back: where it was left", math.abs(bx - (cx + 10.0)) < 3.0, string.format("%.1f", bx))
  -- Forget it from inside.
  N.SET_PED_INTO_VEHICLE(me(), back, -1)
  wait_until(function() return Nb.IS_PED_IN_VEHICLE(me(), back, false) end, 3000)
  press(P.config.save_key)
  check("the key again forgets it", #P.order == 0, #P.order)
  N.TASK_LEAVE_VEHICLE(me(), back, 16)
  wait(2000)
  N.DELETE_VEHICLE(native.ref(back))
end
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), false)
log("persist test done: " .. failures .. " failure(s)")
