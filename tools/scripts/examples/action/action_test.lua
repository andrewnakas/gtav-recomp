-- action_test.lua: checks Action Moves' bullet time meter, time scale and ragdoll in the game.
-- Needs --gtav_scripts_test=true and the action folder in scripts/. Logs PASS/FAIL lines.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)

local A = require("action_shared")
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
check("action moves are running", A.menus ~= nil)
if not A.menus then log("action test done: 1 failure(s)") return end
local used = {"SET_TIME_SCALE", "SET_TIMECYCLE_MODIFIER", "SET_TIMECYCLE_MODIFIER_STRENGTH", "CLEAR_TIMECYCLE_MODIFIER",
  "IS_PLAYER_FREE_AIMING", "IS_CONTROL_JUST_PRESSED", "SET_PED_TO_RAGDOLL", "IS_PED_RAGDOLL", "RESET_PED_RAGDOLL_TIMER"}
local missing = {}
for _, n in ipairs(used) do if not native.exists(n) then missing[#missing + 1] = n end end
check("every command Action Moves uses exists", #missing == 0, table.concat(missing, " "))

-- Bullet time: the game clock slows down; the meter drains; off again refills it.
press(A.config.bullet_key)
check("bullet time on", A.state.bullet == true and A.state.scale < 1.0, A.state.scale)
local g0, r0 = N.GET_GAME_TIMER(), game.time()
wait(2000)
local game_ms, real_ms = N.GET_GAME_TIMER() - g0, game.time() - r0
check("the game runs slower than real time", game_ms < real_ms * 0.6, game_ms .. " game ms in " .. real_ms .. " ms")
check("the meter drains", A.state.meter < 0.9, string.format("%.2f", A.state.meter))
local m = A.state.meter
press(A.config.bullet_key)
check("bullet time off: normal speed", A.state.bullet == false and A.state.scale == 1.0, A.state.scale)
wait(2000)
check("the meter refills", A.state.meter > m, string.format("%.2f -> %.2f", m, A.state.meter))

-- Running out stops it by itself.
A.state.meter = 0.1
press(A.config.bullet_key)
check("an empty meter ends bullet time", wait_until(function() return not A.state.bullet end, 4000))
check("normal speed after it runs out", A.state.scale == 1.0, A.state.scale)

-- Ragdoll on demand.
press(A.config.ragdoll_key)
check("the ragdoll key knocks the player over", wait_until(function() return Nb.IS_PED_RAGDOLL(me()) end, 1500))
wait(4000)
check("and the player gets up again", not Nb.IS_PED_RAGDOLL(me()))

log("action test done: " .. failures .. " failure(s)")
