-- survival_test.lua: checks Survival Needs: the bars run down (sped up here), buying only works at a
-- store, carried food can be eaten, empty food hurts, empty energy weakens, sleep restores.
-- Needs --gtav_scripts_test=true.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)

local S = require("survival_shared")
local failures = 0
local function check(name, ok, detail)
  if not ok then failures = failures + 1 end
  log((ok and "PASS " or "FAIL ") .. name .. (detail ~= nil and (": " .. tostring(detail)) or ""))
end
local function wait_until(f, ms)
  local t0 = game.time()
  while game.time() - t0 < ms do if f() then return true end wait(50) end
  return f()
end
local function me() return N.PLAYER_PED_ID() end
local function good(name) for _, g in ipairs(S.GOODS) do if g[1] == name then return g end end end

wait(3000)
check("survival needs is running", S.menus ~= nil and S.needs ~= nil)
if not S.menus then log("survival test done: 1 failure(s)") return end
local used = {"GET_CLOSEST_OBJECT_OF_TYPE", "DISABLE_CONTROL_ACTION", "SET_PED_MOVE_RATE_OVERRIDE", "IS_PED_SPRINTING",
  "IS_PED_RUNNING", "IS_PED_SWIMMING", "ADD_TO_CLOCK_TIME", "DO_SCREEN_FADE_OUT", "IS_SCREEN_FADED_OUT", "IS_HUD_HIDDEN",
  "SET_RUN_SPRINT_MULTIPLIER_FOR_PLAYER", "IS_ENTITY_IN_WATER", "SHAKE_GAMEPLAY_CAM", "STOP_GAMEPLAY_CAM_SHAKING",
  "SET_TIMECYCLE_MODIFIER", "CLEAR_TIMECYCLE_MODIFIER"}
local missing = {}
for _, n in ipairs(used) do if not native.exists(n) then missing[#missing + 1] = n end end
check("every command Survival Needs uses exists", #missing == 0, table.concat(missing, " "))
local start_cash = S.cash()
local x0, y0, z0 = Nv.GET_ENTITY_COORDS(me(), true)

-- Running down, sped up (full to empty in 12 s).
S.needs.food, S.needs.water, S.needs.energy = 100, 100, 100
local saved_rates = S.config.minutes_to_empty
S.config.minutes_to_empty = {food = 0.2, water = 0.2, energy = 0.2}
wait(3000)
check("the bars run down", S.needs.food < 85 and S.needs.water < 85 and S.needs.energy < 95,
  string.format("%.0f %.0f %.0f", S.needs.food, S.needs.water, S.needs.energy))
S.config.minutes_to_empty = saved_rates

-- Buying: not out here, yes in a store.
N.SET_ENTITY_COORDS(me(), 200.0, -1500.0, 29.2, false, false, false, false)
wait(1500)
check("no buying away from a store", not S.buy(good("Water"), false))
N.SET_ENTITY_COORDS(me(), 25.7, -1347.3, 29.5, false, false, false, false)
wait(2500)
check("inside a 24/7", S.at_shop())
check("buy water to carry", S.buy(good("Water"), false) and (S.pockets["Water"] or 0) == 1, S.pockets["Water"])
if start_cash < 1e9 then check("it cost $2", S.cash() == start_cash - 2, start_cash .. " -> " .. S.cash()) end
check("the vending machine check runs", pcall(S.at_vending))
S.needs.water = 20
check("drink the water", S.use(good("Water")) and math.abs(S.needs.water - 65) < 1 and (S.pockets["Water"] or 0) == 0,
  S.needs.water)
check("can't drink what you don't have", not S.use(good("Water")))
check("buy a sandwich and eat it now", S.buy(good("Sandwich"), true))

-- Medicine is only for carrying (and cures).
check("buy medicine to carry", S.buy(good("Medicine"), false) and (S.pockets["Medicine"] or 0) == 1)
-- A full stomach heals a little.
N.SET_ENTITY_HEALTH(me(), 150)
S.needs.food = 60
S.pockets["Sandwich"] = 1
local hb = N.GET_ENTITY_HEALTH(me())
check("a full stomach heals", S.use(good("Sandwich")) and N.GET_ENTITY_HEALTH(me()) >= hb + 14, hb .. " -> " .. N.GET_ENTITY_HEALTH(me()))
-- An energy drink: faster sprinting for a minute.
check("buy an energy drink", S.buy(good("Energy drink"), true))
check("sprinting faster", S.state.boost_until > game.time() + 50000)
S.state.boost_until = game.time() - 1
wait(500)
check("and it wears off", S.state.boost_until == 0)
-- Food stands.
local stand_missing = {}
for _, m in ipairs(S.STANDS) do if not Nb.IS_MODEL_IN_CDIMAGE(joaat(m)) then stand_missing[#stand_missing + 1] = m end end
check("the food stands are in the game", #stand_missing == 0, table.concat(stand_missing, " "))
N.SET_ENTITY_COORDS(me(), 180.0, -990.0, 30.1, false, false, false, false)  -- (Legion Square: open, nothing overhead)
wait(2000)
check("no burger away from a stand", not S.buy(good("Burger"), true))
local sm = joaat(S.STANDS[2])
N.REQUEST_MODEL(sm)
wait_until(function() return Nb.HAS_MODEL_LOADED(sm) end, 3000)
local sx, sy, sz = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 2.0, -1.0)
local stand = N.CREATE_OBJECT(sm, sx, sy, sz, false, false, false)
if stand == 0 then wait(500) stand = N.CREATE_OBJECT(sm, sx, sy, sz, false, false, false) end
wait(300)
if stand ~= 0 then N.FREEZE_ENTITY_POSITION(stand, true) end  -- (at your feet: "on the ground" can find a roof above)
wait(500)
local qx, qy, qz = Nv.GET_ENTITY_COORDS(stand, true)
local mx, my, mz = Nv.GET_ENTITY_COORDS(me(), true)
check("at a burger stand", S.at_stand(), string.format("stand %d, loaded %s, %.1f m away, %.1f m up", stand,
  tostring(Nb.HAS_MODEL_LOADED(sm)), math.sqrt((qx - mx) ^ 2 + (qy - my) ^ 2), qz - mz))
S.needs.food = 10
check("buy a burger there", S.buy(good("Burger"), true) and math.abs(S.needs.food - 65) < 1, S.needs.food)
N.DELETE_OBJECT(native.ref(stand))
-- Drinking the water: only in it; it can make you sick, medicine cures.
check("no drinking on dry land", not S.drink_water(false))
N.SET_ENTITY_COORDS(me(), -1900.0, -1300.0, 0.5, false, false, false, false)
check("in the sea", wait_until(function() return Nb.IS_ENTITY_IN_WATER(me()) end, 4000))
S.needs.water = 10
check("drink the sea water", S.drink_water(true) and S.needs.water > 44, S.needs.water)
check("and get sick", (S.needs.sick or 0) > 500)
S.needs.food = 50
wait(2000)
check("sick: the world sways", S.state.sick_fx)
check("medicine cures it", S.use(good("Medicine")) and S.needs.sick == 0 and not S.state.sick_fx)
N.SET_ENTITY_COORDS(me(), 200.0, -1500.0, 29.2, false, false, false, false)
wait(1500)
-- Difficulty: hard runs down faster than easy.
S.needs.food, S.needs.water, S.needs.energy = 100, 100, 100
S.config.minutes_to_empty = {food = 0.5, water = 0.5, energy = 0.5}
S.set_difficulty(1)
wait(2000)
local easy = 100 - S.needs.food
S.needs.food = 100
S.set_difficulty(4)
wait(2000)
local hard = 100 - S.needs.food
check("survivalist runs down faster than easy", hard > easy * 3, string.format("%.1f vs %.1f", hard, easy))
S.set_difficulty(2)
S.config.minutes_to_empty = saved_rates
-- Empty food hurts; empty energy weakens.
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), false)
N.SET_ENTITY_HEALTH(me(), 200)
S.needs.food = 0
local h0 = N.GET_ENTITY_HEALTH(me())
wait(7000)
check("an empty stomach costs health", N.GET_ENTITY_HEALTH(me()) < h0, h0 .. " -> " .. N.GET_ENTITY_HEALTH(me()))
S.needs.food, S.needs.energy = 100, 0
wait(500)
check("no energy: weak", S.state.weak == true)

-- Sleep.
local hour = N.GET_CLOCK_HOURS()
check("sleep", S.sleep())
check("8 hours passed", N.GET_CLOCK_HOURS() == (hour + 8) % 24, hour .. " -> " .. N.GET_CLOCK_HOURS())
check("energy full again", S.needs.energy > 99 and not S.state.weak, S.needs.energy)
wait_until(function() return Nb.IS_SCREEN_FADED_IN() end, 5000)
-- A nap: two hours, a third of the energy.
S.needs.energy = 20
hour = N.GET_CLOCK_HOURS()
check("nap", S.sleep(2))
check("2 hours passed", N.GET_CLOCK_HOURS() == (hour + 2) % 24, hour .. " -> " .. N.GET_CLOCK_HOURS())
check("a third more energy", math.abs(S.needs.energy - 53.3) < 1.5, S.needs.energy)
wait_until(function() return Nb.IS_SCREEN_FADED_IN() end, 5000)

-- Put things back.
S.needs.food, S.needs.water, S.needs.energy = 100, 100, 100
if start_cash < 1e9 then N.STAT_SET_INT(joaat("SP" .. (({[0x0D7114C9] = 0, [0x9B22DBAF] = 1, [0x9B810FA2] = 2})[N.GET_ENTITY_MODEL(me()) & 0xFFFFFFFF]) .. "_TOTAL_CASH"), start_cash, true) end
N.SET_ENTITY_COORDS(me(), x0, y0, z0, false, false, false, false)
log("survival test done: " .. failures .. " failure(s)")
