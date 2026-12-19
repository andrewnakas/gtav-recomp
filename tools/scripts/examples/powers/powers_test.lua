-- powers_test.lua: checks Superpowers' flight, force push and fall protection in the game.
-- Needs --gtav_scripts_test=true and the powers folder in scripts/. Logs PASS/FAIL lines.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)

local P = require("powers_shared")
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
check("superpowers are running", P.menus ~= nil)
if not P.menus then log("powers test done: 1 failure(s)") return end
local used = {"SET_ENTITY_HAS_GRAVITY", "SET_ENTITY_VELOCITY", "GET_ENTITY_VELOCITY", "GET_GAMEPLAY_CAM_ROT",
  "TASK_SKY_DIVE", "SET_PED_CAN_RAGDOLL", "SET_PED_TO_RAGDOLL", "APPLY_FORCE_TO_ENTITY", "SET_ENTITY_PROOFS",
  "GET_ENTITY_HEIGHT_ABOVE_GROUND", "IS_PED_IN_MELEE_COMBAT", "HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY",
  "CLEAR_ENTITY_LAST_DAMAGE_ENTITY", "SHAKE_GAMEPLAY_CAM", "GET_DISABLED_CONTROL_NORMAL", "IS_PED_FALLING",
  "SET_SUPER_JUMP_THIS_FRAME", "SET_RUN_SPRINT_MULTIPLIER_FOR_PLAYER"}
local missing = {}
for _, n in ipairs(used) do if not native.exists(n) then missing[#missing + 1] = n end end
check("every command Superpowers uses exists", #missing == 0, table.concat(missing, " "))

-- Flight: take off, hover without falling, land.
P.on.flight = true
local _, _, z0 = Nv.GET_ENTITY_COORDS(me(), true)
press(P.config.fly_key)
check("flight starts", P.state.flying == true)
wait(1500)
local _, _, z1 = Nv.GET_ENTITY_COORDS(me(), true)
wait(3000)
local _, _, z2 = Nv.GET_ENTITY_COORDS(me(), true)
check("took off", z1 > z0 + 0.5, string.format("%.1f -> %.1f", z0, z1))
check("hovers (no gravity) with no input", math.abs(z2 - z1) < 2.0, string.format("%.1f -> %.1f", z1, z2))
press(P.config.fly_key)
check("lands on the hotkey", P.state.flying == false)
check("gravity back on", wait_until(function()
  local _, _, z = Nv.GET_ENTITY_COORDS(me(), true)
  return z < z2 - 0.3 or Nf.GET_ENTITY_HEIGHT_ABOVE_GROUND(me()) < 1.5 end, 4000))
wait(2000)

-- Force push: a ped 5 m away is thrown more than 3 m.
local h = joaat("A_M_Y_SKATER_01")
N.REQUEST_MODEL(h)
wait_until(function() return Nb.HAS_MODEL_LOADED(h) end, 5000)
local px, py, pz = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 5.0, 0.0)
local ped = N.CREATE_PED(4, h, px, py, pz, 0.0, false, false)
N.SET_MODEL_AS_NO_LONGER_NEEDED(h)
wait(1000)
local ax, ay = Nv.GET_ENTITY_COORDS(ped, true)
P.on.push = true
press(P.config.push_key)
check("force push reaches someone", (P.last_push or 0) >= 1, P.last_push)
wait(1500)
local bx, by = Nv.GET_ENTITY_COORDS(ped, true)
local moved = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
check("the ped is thrown more than 3 m", moved > 3.0, string.format("%.1f m", moved))
N.DELETE_PED(native.ref(ped))

-- No fall damage: dropped from 25 m, the player lands with the same health.
P.on.jump = true
local x, y, z = Nv.GET_ENTITY_COORDS(me(), true)
local before = N.GET_ENTITY_HEALTH(me())
N.SET_ENTITY_COORDS(me(), x, y, z + 25.0, false, false, false, false)
wait_until(function() return Nb.IS_ENTITY_IN_AIR(me()) or Nb.IS_PED_FALLING(me()) end, 2000)
wait_until(function() return not (Nb.IS_ENTITY_IN_AIR(me()) or Nb.IS_PED_FALLING(me())) end, 8000)
wait(1000)
local after = N.GET_ENTITY_HEALTH(me())
check("a 25 m fall does no damage", after >= before and not Nb.IS_ENTITY_DEAD(me()), before .. " -> " .. after)

log("powers test done: " .. failures .. " failure(s)")
