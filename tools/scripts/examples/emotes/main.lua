-- Emotes: an original example mod in the spirit of the popular PC animation and emote menus.
--
-- X (on foot; change it in `config` below; also in the controller's Mods menu) opens the menu:
--   Actions      the game's ambient actions (scenarios): smoke, drink coffee, lean, sit, fish,
--                work out, take photos, play music, ...; they bring their props
--   Gestures     wave, point, shrug, hands up, cross arms, ...
--   Dances
--   Walk style   drunk, injured, gangster, business, ... (kept until changed)
--   With someone   emotes with the nearest person: high five, hug, handshake, dance together
--   Hold           a beer, a coffee, an umbrella, a phone, a rose (in your hand while you walk)
--   Sit here       on the nearest bench or chair
--   Mood           your face: happy, angry, sulking, smug, ... (kept until changed)
--   Favourites     add the last emote; Left Alt + 1-6 plays favourite 1-6
--   Fall over
-- Shift + X repeats the last emote. Moving (or X again with the menu closed) stops it.

local Menu = require("menu")
local E = require("emotes_shared")

local config = {menu_key = "X", repeat_mod = "Left Shift", quick_mod = "Left Alt", refuse_chance = 0.2}
local ACTIONS = {
  {"Smoke", "WORLD_HUMAN_SMOKING"}, {"Coffee", "WORLD_HUMAN_AA_COFFEE"}, {"Drink", "WORLD_HUMAN_DRINKING"},
  {"Lean on a wall", "WORLD_HUMAN_LEANING"}, {"Hang out", "WORLD_HUMAN_HANG_OUT_STREET"},
  {"Phone", "WORLD_HUMAN_STAND_MOBILE"}, {"Take photos", "WORLD_HUMAN_PAPARAZZI"},
  {"Tourist map", "WORLD_HUMAN_TOURIST_MAP"}, {"Binoculars", "WORLD_HUMAN_BINOCULARS"},
  {"Clipboard", "WORLD_HUMAN_CLIPBOARD"}, {"Guard", "WORLD_HUMAN_GUARD_STAND"}, {"Cop idle", "WORLD_HUMAN_COP_IDLES"},
  {"Play music", "WORLD_HUMAN_MUSICIAN"}, {"Party", "WORLD_HUMAN_PARTYING"}, {"Cheer", "WORLD_HUMAN_CHEERING"},
  {"Statue", "WORLD_HUMAN_HUMAN_STATUE"}, {"Push-ups", "WORLD_HUMAN_PUSH_UPS"}, {"Sit-ups", "WORLD_HUMAN_SIT_UPS"},
  {"Flex", "WORLD_HUMAN_MUSCLE_FLEX"}, {"Yoga", "WORLD_HUMAN_YOGA"}, {"Jog on the spot", "WORLD_HUMAN_JOG_STANDING"},
  {"Sunbathe", "WORLD_HUMAN_SUNBATHE"}, {"Sunbathe (back)", "WORLD_HUMAN_SUNBATHE_BACK"},
  {"Picnic", "WORLD_HUMAN_PICNIC"}, {"Fish", "WORLD_HUMAN_STAND_FISHING"}, {"Hammer", "WORLD_HUMAN_HAMMERING"},
  {"Weld", "WORLD_HUMAN_WELDING"}, {"Garden", "WORLD_HUMAN_GARDENER_PLANT"}, {"Leaf blower", "WORLD_HUMAN_GARDENER_LEAF_BLOWER"},
  {"Clean", "WORLD_HUMAN_MAID_CLEAN"}, {"Passed out", "WORLD_HUMAN_BUM_SLUMPED"}, {"Stupor", "WORLD_HUMAN_STUPOR"},
}
-- {name, dictionary, clip, flags}: 49 = loop, upper body only, can move; 1 = loop; 0 = once.
local GESTURES = {
  {"Wave", "gestures@m@standing@casual", "gesture_hello", 48}, {"Point", "gestures@m@standing@casual", "gesture_point", 48},
  {"Shrug", "gestures@m@standing@casual", "gesture_shrug_hard", 48}, {"Come here", "gestures@m@standing@casual", "gesture_come_here_soft", 48},
  {"No way", "gestures@m@standing@casual", "gesture_no_way", 48}, {"Easy now", "gestures@m@standing@casual", "gesture_easy_now", 48},
  {"Bring it on", "gestures@m@standing@casual", "gesture_bring_it_on", 48},
  {"Hands up", "missminuteman_1ig_2", "handsup_base", 49}, {"Cross arms", "amb@world_human_hang_out_street@female_arms_crossed@base", "base", 49},
  {"Surrender (kneel)", "random@arrests", "kneeling_arrest_idle", 1},
}
local DANCES = {
  {"Groove", "misschinese2_crystalmazemcs1_cs", "dance_loop_tao", 1},
  {"Mountain dance", "special_ped@mountain_dancer@monologue_3@monologue_3a", "mnt_dnc_buttwag", 1},
  {"Club", "mini@strip_club@private_dance@part1", "priv_dance_p1", 1},
  {"Shuffle", "missfbi3_sniping", "dance_m_default", 1},
  {"Celebrate", "rcmfanatic1celebrate", "celebrate", 1},
}
local WALKS = {
  {"Normal", nil}, {"Drunk", "move_m@drunk@verydrunk"}, {"Tipsy", "move_m@drunk@slightlydrunk"},
  {"Injured", "move_m@injured"}, {"Business", "move_m@business@a"}, {"Gangster", "move_m@gangster@generic"},
  {"Hipster", "move_m@hipster@a"}, {"Quick", "move_m@quick"}, {"Sad", "move_m@sad@a"},
  {"Shady", "move_m@shadyped@a"},
  {"Brave", "move_m@brave"}, {"Sassy", "move_f@sexy@a"},
}
-- With someone: {name, dictionary, your clip, their clip}; "dance" plays a dance for both.
local PAIRS = {
  {"High five", "mp_ped_interaction", "highfive_guy_a", "highfive_guy_b"},
  {"Hug", "mp_ped_interaction", "hugs_guy_a", "hugs_guy_b"},
  {"Handshake", "mp_common", "givetake1_a", "givetake1_b"},
  {"Dance together", "dance"},
}
-- Hold: {name, prop, dictionary, clip, x, y, z, rx, ry, rz} on the right hand.
local HOLD = {
  {"Beer", "prop_amb_beer_bottle", "amb@world_human_drinking@beer@male@base", "base", 0.0, 0.0, 0.05, 0.0, 0.0, 0.0},
  {"Coffee", "p_amb_coffeecup_01", "amb@world_human_drinking@coffee@male@base", "base", 0.0, 0.0, 0.0, 0.0, 0.0, 0.0},
  {"Umbrella", "p_amb_brolly_01", "amb@world_human_drinking@coffee@male@base", "base", 0.0, 0.0, 0.0, 0.0, 0.0, 0.0},
  {"Phone", "prop_npc_phone", "cellphone@", "cellphone_text_read_base", 0.0, 0.0, 0.0, 0.0, 0.0, 0.0},
  {"Rose", "prop_single_rose", "amb@world_human_drinking@coffee@male@base", "base", 0.0, 0.0, 0.0, 0.0, 0.0, 0.0},
}
-- Seats: {model, scenario, height}.
local SEATS = {}
for _, m in ipairs({"prop_bench_01a", "prop_bench_01b", "prop_bench_01c", "prop_bench_02", "prop_bench_03",
  "prop_bench_04", "prop_bench_05", "prop_bench_06", "prop_bench_08", "prop_bench_09", "prop_bench_10",
  "prop_bench_11", "prop_wait_bench_01", "prop_ld_bench01"}) do SEATS[#SEATS + 1] = {m, "PROP_HUMAN_SEAT_BENCH", 0.5} end
for _, m in ipairs({"prop_chair_01a", "prop_chair_01b", "prop_chair_02", "prop_chair_03", "prop_chair_04a",
  "prop_chair_05", "prop_chair_08", "prop_off_chair_01", "prop_off_chair_03", "prop_off_chair_05",
  "prop_table_03_chr"}) do SEATS[#SEATS + 1] = {m, "PROP_HUMAN_SEAT_CHAIR", 0.5} end
local MOODS = {{"Normal", nil}, {"Happy", "mood_happy_1"}, {"Angry", "mood_angry_1"}, {"Sulking", "mood_sulk_1"},
  {"Stressed", "mood_stressed_1"}, {"Smug", "mood_smug_1"}, {"Drunk", "mood_drunk_1"}, {"Sleepy", "mood_sleeping_1"},
  {"Injured", "mood_injured_1"}}
E.ACTIONS, E.GESTURES, E.DANCES, E.WALKS, E.config = ACTIONS, GESTURES, DANCES, WALKS, config
E.PAIRS, E.HOLD, E.SEATS, E.MOODS = PAIRS, HOLD, SEATS, MOODS

local state = {playing = nil, last = nil, walk = storage.get("walk", 1), mood = storage.get("mood", 1), started = 0}
E.state = state
local function me() return N.PLAYER_PED_ID() end
local function notify(text)
  N.BEGIN_TEXT_COMMAND_THEFEED_POST("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(text)
  N.END_TEXT_COMMAND_THEFEED_POST_TICKER(false, false)
end
local function can_emote()
  local p = me()
  return not Nb.IS_PED_IN_ANY_VEHICLE(p, false) and not Nb.IS_ENTITY_DEAD(p) and not Nb.IS_PED_FALLING(p)
    and not Nb.IS_PED_SWIMMING(p) and not Nb.IS_PED_RAGDOLL(p)
end

local function stop()
  if not state.playing then return end
  local p = me()
  if state.playing.kind == "action" then N.CLEAR_PED_TASKS(p)
  else N.STOP_ANIM_TASK(p, state.playing.dict, state.playing.clip, 2.0) N.CLEAR_PED_SECONDARY_TASK(p) end
  if state.playing.dict then N.REMOVE_ANIM_DICT(state.playing.dict) end
  if state.prop and Nb.DOES_ENTITY_EXIST(state.prop) then
    N.DETACH_ENTITY(state.prop, true, true)
    N.DELETE_OBJECT(native.ref(state.prop))
  end
  state.prop = nil
  state.playing = nil
end
E.stop = stop

local function load_dict(dict)
  N.REQUEST_ANIM_DICT(dict)
  local t0 = game.time()
  while not Nb.HAS_ANIM_DICT_LOADED(dict) do
    if game.time() - t0 > 3000 then return false end
    wait(0)
  end
  return true
end
E.load_dict = load_dict

local function load_model(m)
  if not Nb.IS_MODEL_IN_CDIMAGE(m) then return false end
  N.REQUEST_MODEL(m)
  local t0 = game.time()
  while not Nb.HAS_MODEL_LOADED(m) do
    if game.time() - t0 > 3000 then return false end
    wait(0)
  end
  return true
end

-- Plays one: {kind = "action", name, scenario}, {kind = "anim", name, dict, clip, flags} or
-- {kind = "hold", name, model, dict, clip, at = offsets}.
local function play(e)
  if not can_emote() then notify("Emotes: not now") return false end
  stop()
  local p = me()
  if e.kind == "action" then
    N.CLEAR_PED_TASKS(p)
    N.TASK_START_SCENARIO_IN_PLACE(p, e.scenario, 0, true)
  elseif e.kind == "hold" then
    local m = joaat(e.model)
    if not load_dict(e.dict) or not load_model(m) then notify("Emotes: " .. e.name .. " isn't in this game") return false end
    local x, y, z = Nv.GET_ENTITY_COORDS(p, true)
    local obj = N.CREATE_OBJECT(m, x, y, z + 0.2, true, true, false)
    N.SET_MODEL_AS_NO_LONGER_NEEDED(m)
    local o = e.at
    N.ATTACH_ENTITY_TO_ENTITY(obj, p, N.GET_PED_BONE_INDEX(p, 28422), o[1], o[2], o[3], o[4], o[5], o[6],
      true, true, false, true, 1, true)
    N.TASK_PLAY_ANIM(p, e.dict, e.clip, 4.0, -4.0, -1, 49, 0.0, false, false, false)
    state.prop = obj
  else
    if not load_dict(e.dict) then notify("Emotes: " .. e.name .. " isn't in this game") return false end
    N.TASK_PLAY_ANIM(p, e.dict, e.clip, 4.0, -4.0, -1, e.flags, 0.0, false, false, false)
  end
  state.playing, state.last, state.started = e, e, game.time()
  return true
end
E.play = play

local function set_walk(i)
  state.walk = i
  storage.set("walk", i)
  local p = me()
  local set = WALKS[i][2]
  if not set then N.RESET_PED_MOVEMENT_CLIPSET(p, 0.5) return true end
  N.REQUEST_ANIM_SET(set)
  local t0 = game.time()
  while not Nb.HAS_ANIM_SET_LOADED(set) do
    if game.time() - t0 > 3000 then notify("Emotes: that walk isn't in this game") return false end
    wait(0)
  end
  N.SET_PED_MOVEMENT_CLIPSET(p, set, 0.5)
  return true
end
E.set_walk = set_walk

local function set_mood(i)
  state.mood = i
  storage.set("mood", i)
  local p = me()
  if MOODS[i][2] then N.SET_FACIAL_IDLE_ANIM_OVERRIDE(p, MOODS[i][2], 0) else N.CLEAR_FACIAL_IDLE_ANIM_OVERRIDE(p) end
  return true
end
E.set_mood = set_mood

-- The nearest person on foot within `r` metres.
local function nearest_person(r)
  local p = me()
  local x, y = Nv.GET_ENTITY_COORDS(p, true)
  local best, bd = nil, r * r
  for _, ped in ipairs(world.peds()) do
    if ped ~= p and Nb.IS_PED_HUMAN(ped) and not Nb.IS_ENTITY_DEAD(ped) and not Nb.IS_PED_IN_ANY_VEHICLE(ped, false)
      and not Nb.IS_PED_A_PLAYER(ped) then
      local px, py = Nv.GET_ENTITY_COORDS(ped, true)
      local d = (px - x) ^ 2 + (py - y) ^ 2
      if d < bd then best, bd = ped, d end
    end
  end
  return best
end
E.nearest_person = nearest_person

-- With someone: they come to face you (or turn you down) and you both play your parts.
local function with_someone(pair)
  if not can_emote() then notify("Emotes: not now") return false end
  local other = nearest_person(5.0)
  if not other then notify("Nobody close enough") return false end
  stop()
  local p = me()
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(other, true)
  N.CLEAR_PED_TASKS(other)
  if not E.always_agree and math.random() < config.refuse_chance then
    N.TASK_TURN_PED_TO_FACE_ENTITY(other, p, 1500)
    notify("They're not interested")
    N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(other, false)
    return false
  end
  local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(p, 0.0, 1.0, 0.0)
  N.SET_ENTITY_COORDS_NO_OFFSET(other, x, y, z, false, false, false)
  N.SET_ENTITY_HEADING(other, (Nf.GET_ENTITY_HEADING(p) + 180.0) % 360)
  local dict, mine, theirs, flags = pair[2], pair[3], pair[4], 0
  if dict == "dance" then
    local d = DANCES[math.random(#DANCES)]
    dict, mine, theirs, flags = d[2], d[3], d[3], 1
  end
  if not load_dict(dict) then notify("Emotes: " .. pair[1] .. " isn't in this game") return false end
  N.TASK_PLAY_ANIM(p, dict, mine, 4.0, -4.0, -1, flags, 0.0, false, false, false)
  N.TASK_PLAY_ANIM(other, dict, theirs, 4.0, -4.0, -1, flags, 0.0, false, false, false)
  state.playing = {kind = "anim", name = pair[1], dict = dict, clip = mine, flags = flags, partner = other}
  state.started = game.time()
  E.partner = other
  return true
end
E.with_someone = with_someone

-- Sit on the nearest bench or chair within 3 m.
local function sit()
  if not can_emote() then notify("Emotes: not now") return false end
  local p = me()
  local x, y, z = Nv.GET_ENTITY_COORDS(p, true)
  local best, bd, seat = nil, 3.0 * 3.0, nil
  for _, st in ipairs(SEATS) do
    local o = N.GET_CLOSEST_OBJECT_OF_TYPE(x, y, z, 3.0, joaat(st[1]), false, false, false)
    if o ~= 0 then
      local ox, oy = Nv.GET_ENTITY_COORDS(o, true)
      local d = (ox - x) ^ 2 + (oy - y) ^ 2
      if d < bd then best, bd, seat = o, d, st end
    end
  end
  if not best then notify("No seat here") return false end
  stop()
  local ox, oy, oz = Nv.GET_ENTITY_COORDS(best, true)
  N.TASK_START_SCENARIO_AT_POSITION(p, seat[2], ox, oy, oz + seat[3], (Nf.GET_ENTITY_HEADING(best) + 180.0) % 360,
    0, true, false)
  state.playing, state.started = {kind = "action", name = "Sit"}, game.time()
  return true
end
E.sit = sit

local function fall_over()
  if not can_emote() then return false end
  stop()
  N.SET_PED_TO_RAGDOLL(me(), 3000, 4000, 0, false, false, false)
  return true
end
E.fall_over = fall_over

--- favourites -------------------------------------------------------------------------------------

local BY_ID = {}
local function id_of(e) return e.kind .. ":" .. e.name end
local favs = {}
E.favs = favs
local fav_menu
local function save_favs()
  local ids = {}
  for i, e in ipairs(favs) do ids[i] = id_of(e) end
  storage.set("favs", table.concat(ids, ";"))
  if fav_menu then
    fav_menu:Clear()
    fav_menu:Action("Add the last emote", function() E.add_fav() end)
    for i, e in ipairs(favs) do
      fav_menu:Action(string.format("%d  %s", i, e.name), function() if play(e) then Menu.Close() end end)
    end
    if #favs > 0 then fav_menu:Action("Clear favourites", function() for k = #favs, 1, -1 do favs[k] = nil end save_favs() end) end
  end
end
E.add_fav = function()
  local e = state.last
  if not e then notify("Play an emote first") return false end
  for _, f in ipairs(favs) do if id_of(f) == id_of(e) then return true end end
  if #favs >= 6 then table.remove(favs, 1) end
  favs[#favs + 1] = BY_ID[id_of(e)] or e
  save_favs()
  notify(string.format("Favourite %d: %s (Left Alt + %d)", #favs, e.name, #favs))
  return true
end

--- menu -------------------------------------------------------------------------------------------

local main = Menu.new("Emotes", "MOVE TO STOP")
local function section(title, list, make)
  local sub = Menu.new(title, "MOVE TO STOP")
  for _, it in ipairs(list) do
    local e = make(it)
    sub:Action(it[1], function() if play(e) then Menu.Close() end end)
  end
  main:Submenu(title, sub)
end
local function register(build) return function(it) local e = build(it) BY_ID[id_of(e)] = e return e end end
section("Actions", ACTIONS, register(function(it) return {kind = "action", name = it[1], scenario = it[2]} end))
local anim = register(function(it) return {kind = "anim", name = it[1], dict = it[2], clip = it[3], flags = it[4]} end)
section("Gestures", GESTURES, anim)
section("Dances", DANCES, anim)
section("Hold", HOLD, register(function(it) return {kind = "hold", name = it[1], model = it[2], dict = it[3], clip = it[4],
  at = {it[5], it[6], it[7], it[8], it[9], it[10]}, flags = 49} end))
local pairs_menu = Menu.new("With someone", "THE NEAREST PERSON")
for _, pr in ipairs(PAIRS) do pairs_menu:Action(pr[1], function() if with_someone(pr) then Menu.Close() end end) end
main:Submenu("With someone", pairs_menu)
main:Action("Sit here", function() if sit() then Menu.Close() end end)
fav_menu = Menu.new("Favourites", "LEFT ALT + 1-6")
main:Submenu("Favourites", fav_menu)
for id in storage.get("favs", ""):gmatch("[^;]+") do if BY_ID[id] and #favs < 6 then favs[#favs + 1] = BY_ID[id] end end
save_favs()
local names = {}
for i, w in ipairs(WALKS) do names[i] = w[1] end
main:List("Walk style", names, state.walk, function(_, i) set_walk(i) end)
local mood_names = {}
for i, m in ipairs(MOODS) do mood_names[i] = m[1] end
main:List("Mood", mood_names, state.mood, function(_, i) set_mood(i) end)
main:Action("Fall over", function() if fall_over() then Menu.Close() end end)
main:Action("Stop", stop)
E.menus = {main = main, favourites = fav_menu, pairs = pairs_menu}

--- every frame ------------------------------------------------------------------------------------

local function moving()
  return math.abs(Nf.GET_CONTROL_NORMAL(0, 30)) > 0.3 or math.abs(Nf.GET_CONTROL_NORMAL(0, 31)) > 0.3
    or Nb.IS_CONTROL_PRESSED(0, 22) or Nb.IS_CONTROL_PRESSED(0, 24) or Nb.IS_CONTROL_PRESSED(0, 25)
end

local function update()
  if not state.playing then return end
  -- A partner goes back to their day when it's over.
  local pt = state.playing.partner
  if pt and game.time() - state.started > 4000 and (state.playing.flags or 0) & 1 == 0 then
    if Nb.DOES_ENTITY_EXIST(pt) then N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(pt, false) N.CLEAR_PED_TASKS(pt) end
    state.playing.partner = nil
  end
  if not can_emote() then state.playing = nil return end
  -- Moving stops it (gestures with "can move" set keep playing while walking).
  if game.time() - state.started > 600 and moving() and (state.playing.flags or 0) & 32 == 0 then stop() end
end

function on_stop()
  local pt = state.playing and state.playing.partner
  if pt and Nb.DOES_ENTITY_EXIST(pt) then N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(pt, false) N.CLEAR_PED_TASKS(pt) end
  stop()
  if state.mood ~= 1 then N.CLEAR_FACIAL_IDLE_ANIM_OVERRIDE(me()) end
  if state.walk ~= 1 then N.RESET_PED_MOVEMENT_CLIPSET(me(), 0.0) end
end

-- The saved walk style, once the game has loaded (and again after a character switch).
local walk_ped = nil

function tick()
  local p = me()
  if p ~= walk_ped and Nb.IS_SCREEN_FADED_IN() then
    walk_ped = p
    if state.walk ~= 1 then set_walk(state.walk) end
    if state.mood ~= 1 then set_mood(state.mood) end
  end
  -- Left Alt + 1-6: a favourite.
  if key.down(config.quick_mod) and not Nb.IS_PED_IN_ANY_VEHICLE(p, false) then
    for i = 1, #favs do if key.pressed(tostring(i)) then play(favs[i]) end end
  end
  if key.pressed(config.menu_key) then
    if Menu.IsOpen() then
      Menu.Close()
    elseif not Menu.Active() and not Nb.IS_PED_IN_ANY_VEHICLE(p, false) then  -- (in a car X is duck)
      if key.down(config.repeat_mod) then
        if state.last then play(state.last) end
      elseif state.playing then
        stop()
      else
        Menu.Open(main)
      end
    end
  end
  local ok, err = pcall(update)
  if not ok then log("update failed: " .. tostring(err)) end
  Menu.Update(nil, main)
end

log("Emotes loaded: " .. config.menu_key .. " (on foot) opens the menu")
