-- firstperson_test.lua: checks First Person's camera: on, at the eyes, looking where the game's
-- camera looks, off in vehicles when asked, and off again. Needs --gtav_scripts_test=true.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)

local F = require("firstperson_shared")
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
check("first person is running", F.menus ~= nil)
if not F.menus then log("firstperson test done: 1 failure(s)") return end
local used = {"CREATE_CAM", "DESTROY_CAM", "SET_CAM_ACTIVE", "RENDER_SCRIPT_CAMS", "SET_CAM_ROT", "SET_CAM_FOV",
  "SET_CAM_NEAR_CLIP", "SET_CAM_COORD", "IS_CAM_RENDERING", "GET_CAM_COORD", "GET_PED_BONE_COORDS", "GET_GAMEPLAY_CAM_ROT"}
local missing = {}
for _, n in ipairs(used) do if not native.exists(n) then missing[#missing + 1] = n end end
check("every command First Person uses exists", #missing == 0, table.concat(missing, " "))
F.set_enabled(false)
F.settings.on_foot, F.settings.in_vehicles = true, true

press(F.config.toggle_key)
check("the key turns it on", F.settings.enabled == true)
check("the camera renders", wait_until(function() return F.cam() and Nb.IS_CAM_RENDERING(F.cam()) end, 2000))
wait(500)
local cx, cy, cz = Nv.GET_CAM_COORD(F.cam())
local hx, hy, hz = Nv.GET_PED_BONE_COORDS(me(), 31086, 0.0, 0.0, 0.0)
local d = math.sqrt((cx - hx) ^ 2 + (cy - hy) ^ 2 + (cz - hz) ^ 2)
check("the camera is at the eyes", d < 0.4, string.format("%.2f m from the head", d))
local pitch, _, yaw = Nv.GET_GAMEPLAY_CAM_ROT(2)
local rx, _, rz = Nv.GET_CAM_ROT(F.cam(), 2)
local dyaw = math.abs((rz - yaw + 180) % 360 - 180)
check("it looks where the game's camera looks", dyaw < 3.0 and math.abs(rx - pitch) < 3.0,
  string.format("yaw %.1f vs %.1f, pitch %.1f vs %.1f", rz, yaw, rx, pitch))

-- In vehicles off: a car switches it off, getting out switches it back on.
F.settings.in_vehicles = false
local model = joaat("BLISTA")
N.REQUEST_MODEL(model)
wait_until(function() return Nb.HAS_MODEL_LOADED(model) end, 5000)
local x, y, z = Nv.GET_ENTITY_COORDS(me(), true)
local car = N.CREATE_VEHICLE(model, x + 4.0, y, z, 0.0, false, false)
N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
N.SET_PED_INTO_VEHICLE(me(), car, -1)
check("in a car with 'in vehicles' off: the game's camera", wait_until(function() return not F.state.rendering end, 2000))
F.settings.in_vehicles = true
check("in a car with it on: first person", wait_until(function() return F.state.rendering end, 2000))
N.TASK_LEAVE_VEHICLE(me(), car, 16)
wait(2500)
N.DELETE_VEHICLE(native.ref(car))

press(F.config.toggle_key)
check("the key turns it off", F.settings.enabled == false and wait_until(function() return not Nb.IS_CAM_RENDERING(F.cam()) end, 2000))
log("firstperson test done: " .. failures .. " failure(s)")
