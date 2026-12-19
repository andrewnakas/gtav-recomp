-- photo_test.lua: checks Photo Mode's camera, freeze time and leaving. Needs --gtav_scripts_test=true.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)

local P = require("photo_shared")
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

wait(3000)
check("photo mode is running", P.menus ~= nil)
if not P.menus then log("photo test done: 1 failure(s)") return end
local used = {"GET_GAMEPLAY_CAM_COORD", "GET_GAMEPLAY_CAM_FOV", "HIDE_HUD_AND_RADAR_THIS_FRAME",
  "DISABLE_ALL_CONTROL_ACTIONS", "GET_DISABLED_CONTROL_NORMAL", "IS_DISABLED_CONTROL_PRESSED", "CREATE_CAM",
  "RENDER_SCRIPT_CAMS", "SET_TIMECYCLE_MODIFIER", "SET_TIME_SCALE"}
local missing = {}
for _, n in ipairs(used) do if not native.exists(n) then missing[#missing + 1] = n end end
check("every command Photo Mode uses exists", #missing == 0, table.concat(missing, " "))

local gx, gy, gz = Nv.GET_GAMEPLAY_CAM_COORD()
press(P.config.toggle_key)
check("the key starts it", P.state.active and P.cam() ~= nil)
check("its camera renders", wait_until(function() return P.cam() and Nb.IS_CAM_RENDERING(P.cam()) end, 2000))
local cx, cy, cz = Nv.GET_CAM_COORD(P.cam())
check("it starts where the game's camera was", math.abs(cx - gx) + math.abs(cy - gy) + math.abs(cz - gz) < 3.0,
  string.format("%.1f %.1f %.1f vs %.1f %.1f %.1f", cx, cy, cz, gx, gy, gz))

-- Freeze time from its menu.
local freeze = P.menus.photo.items[1]
freeze.value = true
freeze.fn(true)
wait(200)
local t0 = N.GET_GAME_TIMER()
wait(1000)
check("freeze time stops the game clock", N.GET_GAME_TIMER() - t0 < 100, (N.GET_GAME_TIMER() - t0) .. " ms in 1 s")
local filter = P.menus.photo.items[2]
filter.index = 2
filter.fn(filter.values[2], 2)
check("a filter can be picked", P.state.filter == 2)

press(P.config.toggle_key)
check("the key leaves it", not P.state.active)
check("back to the game's camera", wait_until(function() return P.cam() == nil end, 1000))
local t1 = N.GET_GAME_TIMER()
wait(1000)
check("time runs again after leaving", N.GET_GAME_TIMER() - t1 > 500, (N.GET_GAME_TIMER() - t1) .. " ms in 1 s")
log("photo test done: " .. failures .. " failure(s)")
