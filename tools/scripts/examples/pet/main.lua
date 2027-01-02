-- Pet Companion: an original example mod in the spirit of the popular PC pet and dog companion
-- scripts.
--
-- Right Ctrl opens the menu (change it in `config`; also in the controller's Mods menu): adopt a
-- dog, name it, tell it to follow, stay, guard a spot, or go home; pet it, give it a treat, play
-- fetch, and have it sit or bark.
-- While aiming at someone, Right Ctrl sends the dog after them instead.
-- It follows you on foot, jumps in when you get in a car with a free seat and out when you get out,
-- and joins any fight you are in. Hurt, it gets better when you pet it. If it dies, the vet has
-- it back after two minutes. Your dog is remembered and comes back when you play again.
-- Bond (0-100, saved) grows when you pet it, feed it and play with it, and drops when it gets hurt
-- badly: a closer dog is tougher (more health) and sticks closer.

local Menu = require("menu")
local P = require("pet_shared")

local config = {menu_key = "Right Ctrl", vet_seconds = 120, treat_cost = 10, fetch_distance = 12.0}
local BREEDS = {
  {"Rottweiler", "A_C_ROTTWEILER"}, {"Husky", "A_C_HUSKY"}, {"Retriever", "A_C_RETRIEVER"},
  {"Shepherd", "A_C_SHEPHERD"}, {"Big rottweiler", "A_C_CHOP"},
}
-- The game's dog scenarios, by breed: {sit, bark}.
local TRICKS = {
  A_C_ROTTWEILER = {"WORLD_DOG_SITTING_ROTTWEILER", "WORLD_DOG_BARKING_ROTTWEILER"},
  A_C_CHOP = {"WORLD_DOG_SITTING_ROTTWEILER", "WORLD_DOG_BARKING_ROTTWEILER"},
  A_C_HUSKY = {"WORLD_DOG_SITTING_SHEPHERD", "WORLD_DOG_BARKING_SHEPHERD"},
  A_C_SHEPHERD = {"WORLD_DOG_SITTING_SHEPHERD", "WORLD_DOG_BARKING_SHEPHERD"},
  A_C_RETRIEVER = {"WORLD_DOG_SITTING_RETRIEVER", "WORLD_DOG_BARKING_RETRIEVER"},
}
local BALL = "prop_tennis_ball"
P.TRICKS, P.BALL = TRICKS, BALL
local NAMES = {"Buddy", "Rex", "Luna", "Max", "Daisy", "Duke", "Bella", "Rocky", "Biscuit", "Ziggy"}
P.BREEDS, P.config = BREEDS, config

local state = {
  breed = storage.get("breed", 0), name = storage.get("name", "Buddy"), ped = nil, blip = nil, mode = "follow",
  dead_at = nil, in_car = nil, attack = nil, bond = storage.get("bond", 20), petted_at = -60000, fetch = nil,
}
P.state = state
local function me() return N.PLAYER_PED_ID() end
local function notify(text)
  N.BEGIN_TEXT_COMMAND_THEFEED_POST("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(text)
  N.END_TEXT_COMMAND_THEFEED_POST_TICKER(false, false)
end
local function alive() return state.ped and Nb.DOES_ENTITY_EXIST(state.ped) and not Nb.IS_ENTITY_DEAD(state.ped) end
P.alive = alive

local BOND_NAMES = {{0, "Wary"}, {25, "Friendly"}, {50, "Loyal"}, {80, "Best friend"}}
local function bond_name()
  local name = BOND_NAMES[1][2]
  for _, b in ipairs(BOND_NAMES) do if state.bond >= b[1] then name = b[2] end end
  return name
end
local function max_health() return 300 + 2 * math.floor(state.bond) end
local bond_item
local function add_bond(n)
  local before = bond_name()
  state.bond = math.max(0, math.min(100, state.bond + n))
  storage.set("bond", state.bond)
  if bond_item then bond_item.label = string.format("Bond: %d (%s)", state.bond, bond_name()) end
  if bond_name() ~= before and n > 0 then notify(state.name .. " and you: ~g~" .. bond_name() .. "~s~") end
  if alive() then
    N.SET_ENTITY_MAX_HEALTH(state.ped, max_health())
  end
end
P.add_bond, P.max_health = add_bond, max_health

local function end_fetch()
  local f = state.fetch
  if not f then return end
  if f.ball and Nb.DOES_ENTITY_EXIST(f.ball) then
    N.DETACH_ENTITY(f.ball, true, true)
    N.DELETE_OBJECT(native.ref(f.ball))
  end
  state.fetch = nil
end

local function follow()
  if not alive() then return end
  end_fetch()
  state.mode, state.attack = "follow", nil
  if not Nb.IS_PED_GROUP_MEMBER(state.ped, N.GET_PED_GROUP_INDEX(me())) then
    N.SET_PED_AS_GROUP_MEMBER(state.ped, N.GET_PED_GROUP_INDEX(me()))
    N.SET_PED_NEVER_LEAVES_GROUP(state.ped, true)
  end
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(state.ped, false)  -- it defends you
  N.CLEAR_PED_TASKS(state.ped)
  -- (a closer dog keeps closer)
  N.TASK_FOLLOW_TO_OFFSET_OF_ENTITY(state.ped, me(), 0.5, -1.0, 0.0, 7.0, -1, state.bond >= 50 and 1.5 or 2.5, true)
end
local function leave_group()
  N.SET_PED_NEVER_LEAVES_GROUP(state.ped, false)
  N.REMOVE_PED_FROM_GROUP(state.ped)  -- (a group member keeps following whatever it is told)
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(state.ped, true)  -- an order comes before noise, bodies and traffic
  N.CLEAR_PED_TASKS(state.ped)
end
local function stay()
  if not alive() then return end
  end_fetch()
  state.mode, state.attack = "stay", nil
  leave_group()
  N.TASK_STAND_STILL(state.ped, -1)
end
-- Guard: stays here and goes for anyone who fights near it.
local function guard()
  if not alive() then return false end
  end_fetch()
  state.mode, state.attack = "guard", nil
  leave_group()
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(state.ped, false)  -- it has to notice fights
  N.TASK_GUARD_CURRENT_POSITION(state.ped, 12.0, 12.0, true)
  notify(state.name .. " is on guard")
  return true
end
P.follow, P.stay, P.guard = follow, stay, guard

local function trick(which)
  if not alive() or Nb.IS_PED_IN_ANY_VEHICLE(state.ped, false) then return false end
  local t = TRICKS[BREEDS[state.breed][2]]
  if not t then notify(state.name .. " doesn't know that one") return false end
  end_fetch()
  state.mode, state.attack = "trick", nil
  leave_group()
  N.TASK_START_SCENARIO_IN_PLACE(state.ped, t[which], 0, true)
  state.trick_at = game.time()
  return true
end
P.sit = function() return trick(1) end
P.bark = function() return trick(2) end

-- Fetch: a ball lands ahead of you; the dog brings it back.
local function fetch()
  if not alive() or Nb.IS_PED_IN_ANY_VEHICLE(me(), false) or Nb.IS_PED_IN_ANY_VEHICLE(state.ped, false) then
    notify("Play fetch on foot") return false
  end
  end_fetch()
  local m = joaat(BALL)
  if not Nb.IS_MODEL_IN_CDIMAGE(m) then return false end
  N.REQUEST_MODEL(m)
  local t0 = game.time()
  while not Nb.HAS_MODEL_LOADED(m) do
    if game.time() - t0 > 3000 then return false end
    wait(0)
  end
  -- Where it lands: a spot the dog can walk to, as far ahead as asked or else closer. Not one much
  -- higher or lower than you (a ledge, a roof, the road under a bridge) or far off to the side.
  local _, _, pz = Nv.GET_ENTITY_COORDS(me(), true)
  local x, y, z
  for _, part in ipairs({1.0, 0.7, 0.4}) do
    local wx, wy, wz = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, config.fetch_distance * part, 1.0)
    local safe, gz = native.ref(), native.ref()
    if Nb.GET_SAFE_COORD_FOR_PED(wx, wy, wz, true, safe, 16) then
      local sx, sy, sz = safe:vec()
      if (sx - wx) ^ 2 + (sy - wy) ^ 2 < 6.0 * 6.0 and math.abs(sz - pz) < 2.0 then x, y, z = sx, sy, sz + 0.1 break end
    end
    if Nb.GET_GROUND_Z_FOR_3D_COORD(wx, wy, wz + 1.0, gz, false) and math.abs(gz:float() - pz) < 2.0 then
      x, y, z = wx, wy, gz:float() + 0.1 break
    end
  end
  if not x then  -- a slope or stairs everywhere ahead: right in front of you
    x, y = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 3.0, 0.0)
    z = pz - 0.8
  end
  local ball = N.CREATE_OBJECT(m, x, y, z, false, false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(m)
  if ball == 0 then return false end
  state.mode, state.attack = "fetch", nil
  leave_group()
  N.TASK_GO_TO_ENTITY(state.ped, ball, -1, 0.8, 3.0, 0, 0)
  state.fetch = {ball = ball, stage = "run", started = game.time()}
  N.TASK_TURN_PED_TO_FACE_ENTITY(me(), state.ped, 1000)
  notify("Fetch, " .. state.name .. "!")
  return true
end
P.fetch = fetch

local function fetch_update()
  local f = state.fetch
  if not f then return end
  if game.time() - f.started > 40000 or not Nb.DOES_ENTITY_EXIST(f.ball) then follow() return end
  local dx, dy = Nv.GET_ENTITY_COORDS(state.ped, true)
  -- (The game sometimes drops the order, e.g. while the dog still gets up from a trick: not moving
  -- for 1.5 s, it is told again.)
  if not f.at or (dx - f.x) ^ 2 + (dy - f.y) ^ 2 > 1.0 then
    f.x, f.y, f.at = dx, dy, game.time()
  elseif game.time() - f.at > 1500 then
    f.at = game.time()
    N.CLEAR_PED_TASKS_IMMEDIATELY(state.ped)
    if f.stage == "run" then N.TASK_GO_TO_ENTITY(state.ped, f.ball, -1, 0.8, 3.0, 0, 0)
    else N.TASK_GO_TO_ENTITY(state.ped, me(), -1, 1.5, 3.0, 0, 0) end
  end
  if f.stage == "run" then
    local bx, by = Nv.GET_ENTITY_COORDS(f.ball, true)
    if (bx - dx) ^ 2 + (by - dy) ^ 2 < 2.0 * 2.0 then
      N.ATTACH_ENTITY_TO_ENTITY(f.ball, state.ped, N.GET_PED_BONE_INDEX(state.ped, 31086), 0.2, 0.0, 0.0, 0.0, 0.0, 0.0,
        false, false, false, false, 2, true)
      f.stage = "back"
      N.TASK_GO_TO_ENTITY(state.ped, me(), -1, 1.5, 3.0, 0, 0)
    end
  else
    local px, py = Nv.GET_ENTITY_COORDS(me(), true)
    if (px - dx) ^ 2 + (py - dy) ^ 2 < 2.5 * 2.5 then
      follow()
      add_bond(4)
      state.fetched = (state.fetched or 0) + 1
      notify("Good dog, " .. state.name .. "!")
    end
  end
end

local function remove()
  if state.blip then N.REMOVE_BLIP(native.ref(state.blip)) state.blip = nil end
  if state.ped and Nb.DOES_ENTITY_EXIST(state.ped) then
    N.REMOVE_PED_FROM_GROUP(state.ped)
    N.SET_ENTITY_AS_MISSION_ENTITY(state.ped, true, true)
    N.DELETE_PED(native.ref(state.ped))
  end
  state.ped, state.in_car = nil, nil
end

local function spawn()
  remove()
  local b = BREEDS[state.breed]
  if not b then return false end
  local model = joaat(b[2])
  if not Nb.IS_MODEL_IN_CDIMAGE(model) then notify(b[1] .. " isn't in this game") return false end
  N.REQUEST_MODEL(model)
  local t0 = game.time()
  while not Nb.HAS_MODEL_LOADED(model) do
    if game.time() - t0 > 15000 then
      N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
      notify(b[1] .. " could not be loaded, try again")
      return false
    end
    wait(0)
  end
  local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 1.0, -1.5, 0.0)
  local ped = N.CREATE_PED(28, model, x, y, z, Nf.GET_ENTITY_HEADING(me()), false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
  if ped == 0 then return false end
  N.SET_ENTITY_AS_MISSION_ENTITY(ped, true, true)
  N.SET_PED_RELATIONSHIP_GROUP_HASH(ped, N.GET_PED_RELATIONSHIP_GROUP_HASH(me()))
  local group = N.GET_PED_GROUP_INDEX(me())
  N.SET_PED_AS_GROUP_MEMBER(ped, group)
  N.SET_PED_NEVER_LEAVES_GROUP(ped, true)
  N.SET_PED_CAN_BE_TARGETTED_BY_PLAYER(ped, N.PLAYER_ID(), false)
  N.SET_ENTITY_MAX_HEALTH(ped, max_health())
  N.SET_ENTITY_HEALTH(ped, max_health())
  N.SET_PED_COMBAT_ABILITY(ped, 2)
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(ped, false)
  state.ped = ped
  state.blip = N.ADD_BLIP_FOR_ENTITY(ped)
  N.SET_BLIP_COLOUR(state.blip, 3)
  N.SET_BLIP_SCALE(state.blip, 0.7)
  N.BEGIN_TEXT_COMMAND_SET_BLIP_NAME("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(state.name)
  N.END_TEXT_COMMAND_SET_BLIP_NAME(state.blip)
  state.dead_at = nil
  follow()
  return true
end
P.spawn = spawn

local function adopt(i)
  state.breed = i
  storage.set("breed", i)
  if spawn() then notify("Meet " .. state.name .. ", your " .. BREEDS[i][1]:lower()) end
end
P.adopt = adopt

local function attack(target)
  if not alive() or not target or target == 0 or target == state.ped then return false end
  end_fetch()
  state.mode, state.attack = "attack", target
  leave_group()  -- (a group member keeps following instead; following again rejoins)
  N.TASK_COMBAT_PED(state.ped, target, 0, 16)
  return true
end
P.attack = attack

local function pet_it()
  if not alive() then return false end
  local x, y = Nv.GET_ENTITY_COORDS(state.ped, true)
  local px, py = Nv.GET_ENTITY_COORDS(me(), true)
  if (x - px) ^ 2 + (y - py) ^ 2 > 9 then notify(state.name .. " is too far away") return false end
  -- (bond grows once every half a minute of petting; then full health, at the new maximum)
  if game.time() - state.petted_at > 30000 then state.petted_at = game.time() add_bond(3) end
  N.SET_ENTITY_HEALTH(state.ped, max_health())
  N.TASK_TURN_PED_TO_FACE_ENTITY(me(), state.ped, 1500)
  N.PLAY_SOUND_FRONTEND(-1, "PICK_UP", "HUD_FRONTEND_DEFAULT_SOUNDSET", true)
  notify(state.name .. " is happy")
  return true
end
P.pet_it = pet_it

local CHARACTERS = {[0x0D7114C9] = 0, [0x9B22DBAF] = 1, [0x9B810FA2] = 2}
local function treat()
  if not alive() then return false end
  local c = CHARACTERS[N.GET_ENTITY_MODEL(me()) & 0xFFFFFFFF]
  if c then
    local stat, r = joaat("SP" .. c .. "_TOTAL_CASH"), native.ref()
    N.STAT_GET_INT(stat, r, -1)
    if r:int() < config.treat_cost then notify("~r~A treat is $" .. config.treat_cost .. "~s~") return false end
    N.STAT_SET_INT(stat, r:int() - config.treat_cost, true)
  end
  N.SET_ENTITY_HEALTH(state.ped, math.min(max_health(), N.GET_ENTITY_HEALTH(state.ped) + 100))
  add_bond(5)
  N.PLAY_SOUND_FRONTEND(-1, "PICK_UP", "HUD_FRONTEND_DEFAULT_SOUNDSET", true)
  notify(state.name .. " loved that")
  return true
end
P.treat = treat

local function go_home()
  end_fetch()
  remove()
  state.breed = 0
  storage.set("breed", 0)
  notify("Your dog went home. Adopt again from the menu any time.")
end
P.go_home = go_home

--- menu -------------------------------------------------------------------------------------------

local main = Menu.new("Pet Companion", "YOUR DOG")
local adopt_menu = Menu.new("Adopt a dog", "PICK A BREED")
for i, b in ipairs(BREEDS) do adopt_menu:Action(b[1], function() adopt(i) Menu.Close() end) end
main:Submenu("Adopt a dog", adopt_menu)
local name_index = 1
for i, n in ipairs(NAMES) do if n == state.name then name_index = i end end
main:List("Name", NAMES, name_index, function(v)
  state.name = v
  storage.set("name", v)
  if state.blip then
    N.BEGIN_TEXT_COMMAND_SET_BLIP_NAME("STRING")
    N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(v)
    N.END_TEXT_COMMAND_SET_BLIP_NAME(state.blip)
  end
end)
bond_item = main:Action(string.format("Bond: %d (%s)", state.bond, bond_name()), nil)
main:Action("Follow me", follow)
main:Action("Stay here", stay)
main:Action("Guard this spot", guard)
main:Action("Pet", pet_it)
main:Action(string.format("Give a treat ($%d)", config.treat_cost), treat)
main:Action("Play fetch", function() if fetch() then Menu.Close() end end)
main:Action("Sit", function() P.sit() end)
main:Action("Bark", function() P.bark() end)
main:Action("Call it to me", function() if state.breed > 0 then spawn() end end)
main:Action("Send it home", go_home)
P.menus = {main = main}

--- every frame ------------------------------------------------------------------------------------

local pet_ped_owner = nil
local function update()
  local p = me()
  -- (no dog yet: just note who you are, or the first frame after adopting would spawn it again)
  if state.breed == 0 then pet_ped_owner = p return end
  -- A character switch or a fresh start: the dog comes along.
  if p ~= pet_ped_owner and Nb.IS_SCREEN_FADED_IN() and not Nb.IS_PLAYER_SWITCH_IN_PROGRESS() then
    pet_ped_owner = p
    if not state.dead_at then spawn() end
    return
  end
  if state.ped and Nb.DOES_ENTITY_EXIST(state.ped) and Nb.IS_ENTITY_DEAD(state.ped) and not state.dead_at then
    state.dead_at = game.time()
    notify("~r~" .. state.name .. " is hurt badly.~s~ The vet will have it back in " .. config.vet_seconds .. " s.")
    end_fetch()
    add_bond(-10)
    if state.blip then N.REMOVE_BLIP(native.ref(state.blip)) state.blip = nil end
  end
  if state.dead_at then
    if game.time() - state.dead_at > config.vet_seconds * 1000 then
      spawn()
      notify(state.name .. " is back from the vet")
    end
    return
  end
  if not alive() then return end
  -- Cars: in with you, out with you.
  local in_vehicle = Nb.IS_PED_IN_ANY_VEHICLE(p, false)
  if in_vehicle and not state.in_car and state.mode ~= "stay" and state.mode ~= "guard" then
    if state.mode ~= "follow" then follow() end  -- (a trick or a game of fetch ends)
    local v = N.GET_VEHICLE_PED_IS_IN(p, false)
    for _, seat in ipairs({0, 1, 2}) do
      if seat < N.GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS(v) and Nb.IS_VEHICLE_SEAT_FREE(v, seat) then
        N.SET_PED_INTO_VEHICLE(state.ped, v, seat)
        state.in_car = v
        break
      end
    end
    if not state.in_car then state.in_car = -1 end  -- no seat: it waits
  elseif not in_vehicle and state.in_car then
    if state.in_car ~= -1 and Nb.IS_PED_IN_ANY_VEHICLE(state.ped, false) then
      N.TASK_LEAVE_VEHICLE(state.ped, state.in_car, 16)
    end
    state.in_car = nil
    if state.mode == "follow" then follow() end
  end
  fetch_update()
  -- A trick lasts ten seconds, or until you walk off.
  if state.mode == "trick" then
    local x, y = Nv.GET_ENTITY_COORDS(state.ped, true)
    local px, py = Nv.GET_ENTITY_COORDS(p, true)
    if game.time() - state.trick_at > 10000 or (x - px) ^ 2 + (y - py) ^ 2 > 12 * 12 then follow() end
  end
  -- An attack ends when the target is down.
  if state.mode == "attack" and (not state.attack or not Nb.DOES_ENTITY_EXIST(state.attack) or Nb.IS_ENTITY_DEAD(state.attack)) then
    follow()
  end
  -- Too far behind on foot: catch up.
  if state.mode == "follow" and not in_vehicle then
    local x, y, z = Nv.GET_ENTITY_COORDS(state.ped, true)
    local px, py, pz = Nv.GET_ENTITY_COORDS(p, true)
    if (x - px) ^ 2 + (y - py) ^ 2 > 120 * 120 then
      local ox, oy, oz = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(p, 1.0, -2.0, 0.0)
      N.SET_ENTITY_COORDS(state.ped, ox, oy, oz, false, false, false, false)
      follow()
    end
  end
end

function on_stop() end_fetch() remove() end

function tick()
  if key.pressed(config.menu_key) and not Menu.IsOpen() and Nb.IS_PLAYER_FREE_AIMING(N.PLAYER_ID()) and alive() then
    local target = native.ref()
    if Nb.GET_ENTITY_PLAYER_IS_FREE_AIMING_AT(N.PLAYER_ID(), target) and Nb.IS_ENTITY_A_PED(target:int()) then
      if attack(target:int()) then notify("Get them, " .. state.name .. "!") end
    end
  else
    Menu.Update(config.menu_key, main)
  end
  local ok, err = pcall(update)
  if not ok then log("update failed: " .. tostring(err)) end
end

log("Pet Companion loaded: " .. config.menu_key .. " opens the menu")
