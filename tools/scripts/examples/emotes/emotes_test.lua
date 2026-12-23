-- emotes_test.lua: plays every Emotes action, gesture, dance and walk style and lists any the
-- 360 data lacks; checks X opens the menu, stops an emote, and Shift + X repeats it.
-- Needs --gtav_scripts_test=true.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)

local E = require("emotes_shared")
local Menu = require("menu")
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
check("emotes is running", E.menus ~= nil)
if not E.menus then log("emotes test done: 1 failure(s)") return end
local used = {"TASK_START_SCENARIO_IN_PLACE", "TASK_PLAY_ANIM", "REQUEST_ANIM_DICT", "HAS_ANIM_DICT_LOADED",
  "STOP_ANIM_TASK", "REQUEST_ANIM_SET", "HAS_ANIM_SET_LOADED", "SET_PED_MOVEMENT_CLIPSET", "RESET_PED_MOVEMENT_CLIPSET",
  "IS_PED_USING_ANY_SCENARIO", "IS_ENTITY_PLAYING_ANIM", "SET_FACIAL_IDLE_ANIM_OVERRIDE", "CLEAR_FACIAL_IDLE_ANIM_OVERRIDE",
  "TASK_START_SCENARIO_AT_POSITION", "GET_PED_BONE_INDEX", "SET_PED_TO_RAGDOLL", "TASK_TURN_PED_TO_FACE_ENTITY",
  "ATTACH_ENTITY_TO_ENTITY", "GET_CLOSEST_OBJECT_OF_TYPE", "SET_ENTITY_COORDS_NO_OFFSET"}
local missing = {}
for _, n in ipairs(used) do if not native.exists(n) then missing[#missing + 1] = n end end
check("every command Emotes uses exists", #missing == 0, table.concat(missing, " "))
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), true)

press(E.config.menu_key)
check("X opens the menu", wait_until(function() return Menu.Active() == "emotes" end, 1000), Menu.Active())
press(E.config.menu_key)
check("X closes it", Menu.Active() == nil, Menu.Active())

-- Every action (scenario).
local bad = {}
for _, a in ipairs(E.ACTIONS) do
  E.play({kind = "action", name = a[1], scenario = a[2]})
  if not wait_until(function() return Nb.IS_PED_USING_ANY_SCENARIO(me()) end, 2500) then bad[#bad + 1] = a[2] end
  E.stop()
  wait_until(function() return not Nb.IS_PED_USING_ANY_SCENARIO(me()) end, 3000)
  N.CLEAR_PED_TASKS_IMMEDIATELY(me())
  wait(200)
end
check("every action plays (" .. #E.ACTIONS .. ")", #bad == 0, table.concat(bad, " "))

-- Every gesture and dance.
bad = {}
for _, list in ipairs({E.GESTURES, E.DANCES}) do
  for _, g in ipairs(list) do
    local e = {kind = "anim", name = g[1], dict = g[2], clip = g[3], flags = g[4]}
    if not E.play(e) or not wait_until(function() return Nb.IS_ENTITY_PLAYING_ANIM(me(), g[2], g[3], 3) end, 1500) then
      bad[#bad + 1] = g[2] .. "/" .. g[3]
    end
    E.stop()
    wait(200)
  end
end
check("every gesture and dance plays (" .. (#E.GESTURES + #E.DANCES) .. ")", #bad == 0, table.concat(bad, " "))

-- Every walk style.
bad = {}
for i, w in ipairs(E.WALKS) do
  if w[2] then
    N.REQUEST_ANIM_SET(w[2])
    if not wait_until(function() return Nb.HAS_ANIM_SET_LOADED(w[2]) end, 3000) then bad[#bad + 1] = w[2] end
  end
end
check("every walk style loads (" .. (#E.WALKS - 1) .. ")", #bad == 0, table.concat(bad, " "))
check("a walk style can be set", E.set_walk(2) and E.state.walk == 2)
check("and back to normal", E.set_walk(1) and E.state.walk == 1)

-- X stops an emote; Shift + X repeats the last one.
E.play({kind = "action", name = "Smoke", scenario = "WORLD_HUMAN_SMOKING"})
wait(1500)
press(E.config.menu_key)
check("X stops the emote", E.state.playing == nil and Menu.Active() == nil)
wait(1500)
key.inject(E.config.repeat_mod, true)
press(E.config.menu_key)
key.inject(E.config.repeat_mod, false)
check("Shift + X plays it again", E.state.playing ~= nil and E.state.playing.name == "Smoke")
E.stop()
N.CLEAR_PED_TASKS_IMMEDIATELY(me())
wait(500)

-- Holding things: every prop and its pose, in hand.
bad = {}
for _, h in ipairs(E.HOLD) do
  if not Nb.IS_MODEL_IN_CDIMAGE(joaat(h[2])) then bad[#bad + 1] = h[2]
  else
    E.play({kind = "hold", name = h[1], model = h[2], dict = h[3], clip = h[4], at = {h[5], h[6], h[7], h[8], h[9], h[10]},
      flags = 49})
    local prop = E.state.prop
    if not (prop and Nb.IS_ENTITY_ATTACHED_TO_ENTITY(prop, me())
      and wait_until(function() return Nb.IS_ENTITY_PLAYING_ANIM(me(), h[3], h[4], 3) end, 1500)) then
      bad[#bad + 1] = h[1]
    end
    E.stop()
    check("the " .. h[1] .. " goes away after", prop == nil or not Nb.DOES_ENTITY_EXIST(prop))
    wait(200)
  end
end
check("every prop is held (" .. #E.HOLD .. ")", #bad == 0, table.concat(bad, " "))

-- Seats: every bench and chair is in the game; sit on one.
bad = {}
for _, st in ipairs(E.SEATS) do if not Nb.IS_MODEL_IN_CDIMAGE(joaat(st[1])) then bad[#bad + 1] = st[1] end end
check("every seat is in the game (" .. #E.SEATS .. ")", #bad == 0, table.concat(bad, " "))
local bm = joaat(E.SEATS[1][1])
N.REQUEST_MODEL(bm)
wait_until(function() return Nb.HAS_MODEL_LOADED(bm) end, 3000)
local bx, by, bz = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 1.8, -1.0)
local bench = N.CREATE_OBJECT(bm, bx, by, bz, false, false, false)
N.PLACE_OBJECT_ON_GROUND_PROPERLY(bench)
wait(500)
check("sit on the bench", E.sit() and wait_until(function() return Nb.IS_PED_USING_ANY_SCENARIO(me()) end, 4000))
E.stop()
N.CLEAR_PED_TASKS_IMMEDIATELY(me())
N.DELETE_OBJECT(native.ref(bench))
wait(500)

-- Moods: each one sets (and Normal clears).
local ok = true
for i = 1, #E.MOODS do ok = ok and E.set_mood(i) and E.state.mood == i end
check("every mood sets", ok and E.set_mood(1) and E.state.mood == 1)

-- With someone: a person close by joins in.
for _, pr in ipairs(E.PAIRS) do
  if pr[2] ~= "dance" then
    N.REQUEST_ANIM_DICT(pr[2])
    check("the " .. pr[1] .. " animations are in the game",
      wait_until(function() return Nb.HAS_ANIM_DICT_LOADED(pr[2]) end, 3000), pr[2])
  end
end
local pm = joaat("A_M_Y_HIPSTER_01")
N.REQUEST_MODEL(pm)
wait_until(function() return Nb.HAS_MODEL_LOADED(pm) end, 3000)
local px, py, pz = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.5, 1.2, 0.0)
local friend = N.CREATE_PED(4, pm, px, py, pz, 0.0, false, false)
wait(500)
E.always_agree = true
for _, pr in ipairs(E.PAIRS) do
  local played = E.with_someone(pr)
  local both = played and wait_until(function()
    local pl = E.state.playing
    return pl and Nb.IS_ENTITY_PLAYING_ANIM(me(), pl.dict, pl.clip, 3) and Nb.IS_ENTITY_PLAYING_ANIM(friend, pl.dict, pl.clip, 3)
      or (pl and pl.dict == pr[2] and Nb.IS_ENTITY_PLAYING_ANIM(friend, pr[2], pr[4], 3))
  end, 2000)
  check("with someone: " .. pr[1], both and E.partner == friend)
  wait(1500)
  E.stop()
  N.CLEAR_PED_TASKS_IMMEDIATELY(me())
  wait(300)
end
E.always_agree = nil
if Nb.DOES_ENTITY_EXIST(friend) then N.DELETE_PED(native.ref(friend)) end

-- Favourites: add the last emote; Left Alt + 1 plays it.
for k = #E.favs, 1, -1 do E.favs[k] = nil end
E.play({kind = "action", name = "Smoke", scenario = "WORLD_HUMAN_SMOKING"})
check("add a favourite", E.add_fav() and #E.favs == 1 and E.favs[1].name == "Smoke")
E.stop()
N.CLEAR_PED_TASKS_IMMEDIATELY(me())
wait(800)
key.inject(E.config.quick_mod, true)
press("1")
key.inject(E.config.quick_mod, false)
check("Left Alt + 1 plays it", E.state.playing ~= nil and E.state.playing.name == "Smoke")
E.stop()
N.CLEAR_PED_TASKS_IMMEDIATELY(me())
wait(500)

-- Fall over.
check("fall over", E.fall_over() and wait_until(function() return Nb.IS_PED_RAGDOLL(me()) end, 1500))
wait(4500)
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), false)
log("emotes test done: " .. failures .. " failure(s)")
