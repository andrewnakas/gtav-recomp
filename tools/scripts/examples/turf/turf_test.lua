-- turf_test.lua: takes Davis in Turf Wars (three waves, cleared by the test) and checks the zone,
-- the save and the income. Needs --gtav_scripts_test=true and the turf folder in scripts/.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)

local T = require("turf_shared")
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
check("turf wars is running", T.menus ~= nil)
if not T.menus then log("turf test done: 1 failure(s)") return end
local used = {"ADD_BLIP_FOR_RADIUS", "SET_BLIP_ALPHA", "ADD_RELATIONSHIP_GROUP", "SET_RELATIONSHIP_BETWEEN_GROUPS",
  "GET_GROUND_Z_FOR_3D_COORD", "TASK_COMBAT_PED", "SET_PED_KEEP_TASK", "SET_PED_AS_NO_LONGER_NEEDED", "STAT_GET_INT",
  "STAT_SET_INT", "ADD_BLIP_FOR_ENTITY", "SET_BLIP_SCALE", "SET_PED_ACCURACY", "SET_PED_COMBAT_ABILITY", "SET_NEW_WAYPOINT"}
local missing = {}
for _, n in ipairs(used) do if not native.exists(n) then missing[#missing + 1] = n end end
check("every command Turf Wars uses exists", #missing == 0, table.concat(missing, " "))
T.owned.davis = nil

-- Go to Davis (the ground loads around the player before the war).
local davis
for _, z in ipairs(T.zones) do if z.id == "davis" then davis = z end end
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), true)
N.SET_ENTITY_COORDS(me(), davis.x, davis.y, davis.z + 1.0, false, false, false, false)
wait(4000)
press(T.config.war_key)
check("a war starts in Davis", T.war() ~= nil and T.war().zone.id == "davis")

-- Three waves: wait for each, then take its gang members out.
for wave = 1, T.config.waves do
  local ok = wait_until(function() local w = T.war() return w and w.wave == wave and (w.alive or 0) > 0 end, 15000)
  local w = T.war()
  check("wave " .. wave .. " arrives", ok, w and (w.wave .. " / " .. tostring(w.alive)))
  if not ok or not w then break end
  check("wave " .. wave .. " has " .. (3 + wave) .. " gang members", #w.enemies == 3 + wave, #w.enemies)
  for _, e in ipairs(w.enemies) do
    if Nb.DOES_ENTITY_EXIST(e.ped) then N.SET_ENTITY_HEALTH(e.ped, 0) end
  end
end
check("clearing the last wave takes the zone", wait_until(function() return T.war() == nil end, 10000) and T.owned.davis == true)
check("the zone is saved", (T.saved or ""):find("davis") ~= nil, T.saved)

-- Income: one zone pays config.income_per_zone (cash put back afterwards).
local stat = T.cash_stat()
if stat then
  local r = native.ref()
  N.STAT_GET_INT(stat, r, -1)
  local before = r:int()
  local paid = T.pay()
  N.STAT_GET_INT(stat, r, -1)
  check("your zones pay", paid == T.config.income_per_zone and r:int() == before + paid, before .. " -> " .. r:int())
  N.STAT_SET_INT(stat, before, true)
else
  log("SKIP income: not one of the three characters")
end

-- Clean up: Davis back to the Ballas.
T.owned.davis = nil  -- (the mod's saved file was never touched: the test's calls write the test's storage)
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), false)
log("turf test done: " .. failures .. " failure(s)")
