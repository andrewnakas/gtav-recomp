-- pet_test.lua: checks Pet Companion: every breed is in the 360 data, adopting, following,
-- staying, riding along, attacking, the vet, petting, sending home. Needs --gtav_scripts_test=true.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)
require("testkit").open_ground()

local P = require("pet_shared")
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
local function dist(a, b)
  local x1, y1, z1 = Nv.GET_ENTITY_COORDS(a, true)
  local x2, y2, z2 = Nv.GET_ENTITY_COORDS(b, true)
  return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2)
end
local function load(name)
  local m = joaat(name)
  N.REQUEST_MODEL(m)
  wait_until(function() return Nb.HAS_MODEL_LOADED(m) end, 5000)
  return m
end

wait(3000)
check("pet companion is running", P.menus ~= nil)
if not P.menus then log("pet test done: 1 failure(s)") return end
local used = {"TASK_FOLLOW_TO_OFFSET_OF_ENTITY", "TASK_STAND_STILL", "TASK_COMBAT_PED", "SET_PED_AS_GROUP_MEMBER",
  "SET_PED_NEVER_LEAVES_GROUP", "REMOVE_PED_FROM_GROUP", "GET_ENTITY_PLAYER_IS_FREE_AIMING_AT", "IS_PLAYER_FREE_AIMING",
  "SET_ENTITY_MAX_HEALTH", "SET_PED_CAN_BE_TARGETTED_BY_PLAYER", "TASK_GO_TO_ENTITY", "TASK_GUARD_CURRENT_POSITION",
  "TASK_START_SCENARIO_IN_PLACE", "GET_GROUND_Z_FOR_3D_COORD", "GET_SAFE_COORD_FOR_PED", "ATTACH_ENTITY_TO_ENTITY", "GET_PED_BONE_INDEX"}
local missing = {}
for _, n in ipairs(used) do if not native.exists(n) then missing[#missing + 1] = n end end
check("every command Pet Companion uses exists", #missing == 0, table.concat(missing, " "))
local absent = {}
for _, b in ipairs(P.BREEDS) do if not Nb.IS_MODEL_IN_CDIMAGE(joaat(b[2])) then absent[#absent + 1] = b[2] end end
check("every breed is in the game (" .. #P.BREEDS .. ")", #absent == 0, table.concat(absent, " "))
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), true)

P.adopt(1)
local dog = P.state.ped
wait(1500)
dog = P.state.ped
local dogs = 0
for _, ped in ipairs(world.peds()) do if N.GET_ENTITY_MODEL(ped) == N.GET_ENTITY_MODEL(dog or 0) then dogs = dogs + 1 end end
check("one dog, not two", dogs == 1, dogs)
check("adopt a dog", P.alive() and P.state.blip ~= nil and P.state.ped == dog, string.format("ped %s, blip %s", tostring(P.state.ped), tostring(P.state.blip)))
if not P.alive() then log("pet test done: " .. failures .. " failure(s)") return end
-- (Traffic on the save's street can kill the dog, and a dead dog refuses everything after.)
N.SET_ENTITY_INVINCIBLE(dog, true)

-- Follows.
local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 15.0, 0.0)
N.SET_ENTITY_COORDS(me(), x, y, z, false, false, false, false)
check("it follows you", wait_until(function() return dist(dog, me()) < 6.0 end, 20000), string.format("%.1f m", dist(dog, me())))

-- Stays.
P.stay()
wait(1000)
local sx, sy = Nv.GET_ENTITY_COORDS(dog, true)
x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 15.0, 0.0)
N.SET_ENTITY_COORDS(me(), x, y, z, false, false, false, false)
wait(5000)
local nx, ny = Nv.GET_ENTITY_COORDS(dog, true)
check("it stays", math.sqrt((nx - sx) ^ 2 + (ny - sy) ^ 2) < 2.0, string.format("moved %.1f m", math.sqrt((nx - sx) ^ 2 + (ny - sy) ^ 2)))
P.follow()

-- Rides along.
local m = load("BISON")
x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 4.0, 0.0, 0.0)
local car = N.CREATE_VEHICLE(m, x, y, z, 0.0, false, false)
N.SET_MODEL_AS_NO_LONGER_NEEDED(m)
N.SET_PED_INTO_VEHICLE(me(), car, -1)
check("it jumps in your car", wait_until(function() return Nb.IS_PED_IN_VEHICLE(dog, car, false) end, 4000))
N.TASK_LEAVE_VEHICLE(me(), car, 16)
check("and out with you", wait_until(function() return not Nb.IS_PED_IN_ANY_VEHICLE(dog, false) end, 8000))
wait(1000)
N.DELETE_VEHICLE(native.ref(car))

-- Attacks.
m = load("A_M_Y_HIPSTER_01")
x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 8.0, 0.0)
local target = N.CREATE_PED(4, m, x, y, z, 0.0, false, false)
N.SET_MODEL_AS_NO_LONGER_NEEDED(m)
local h0 = N.GET_ENTITY_HEALTH(target)
check("send it after someone", P.attack(target), string.format("dog alive %s, health %s", tostring(P.alive()), tostring(N.GET_ENTITY_HEALTH(dog))))
check("it goes for them", wait_until(function()
  return Nb.IS_PED_IN_COMBAT(dog, target) or N.GET_ENTITY_HEALTH(target) < h0 or dist(dog, target) < 2.5
end, 15000), string.format("%.1f m away, mode %s, in combat %s, target alive %s, in group %s, %.1f m from you", dist(dog, target),
  P.state.mode, tostring(Nb.IS_PED_IN_COMBAT(dog, 0)), tostring(not Nb.IS_ENTITY_DEAD(target)),
  tostring(Nb.IS_PED_GROUP_MEMBER(dog, N.GET_PED_GROUP_INDEX(me()))), dist(dog, me())))
N.SET_ENTITY_HEALTH(target, 0)
check("back to following when they're down", wait_until(function() return P.state.mode == "follow" end, 3000), P.state.mode)
N.DELETE_PED(native.ref(target))

-- Petting heals; the vet brings it back.
N.SET_ENTITY_HEALTH(dog, 250)
x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 1.0, 0.0, 0.0)
N.SET_ENTITY_COORDS(dog, x, y, z, false, false, false, false)
wait(300)
local b0 = P.state.bond
check("petting heals it", P.pet_it() and N.GET_ENTITY_HEALTH(dog) == P.max_health(), N.GET_ENTITY_HEALTH(dog))
check("and the bond grows", P.state.bond == math.min(100, b0 + 3), b0 .. " -> " .. P.state.bond)
check("a closer dog is tougher", N.GET_ENTITY_MAX_HEALTH(dog) == 300 + 2 * math.floor(P.state.bond), N.GET_ENTITY_MAX_HEALTH(dog))
N.SET_ENTITY_HEALTH(dog, 200)
check("a treat heals and bonds", P.treat() and N.GET_ENTITY_HEALTH(dog) == 300 and P.state.bond == math.min(100, b0 + 8),
  N.GET_ENTITY_HEALTH(dog) .. " " .. P.state.bond)

-- Tricks: every breed's scenarios are in the game; sit and bark.
local bad = {}
for _, b in ipairs(P.BREEDS) do if not P.TRICKS[b[2]] then bad[#bad + 1] = b[2] end end
check("every breed knows tricks", #bad == 0, table.concat(bad, " "))
check("sit", P.sit() and wait_until(function() return Nb.IS_PED_USING_ANY_SCENARIO(dog) end, 4000))
check("bark", P.bark() and wait_until(function() return Nb.IS_PED_USING_ANY_SCENARIO(dog) end, 4000))
P.follow()
wait(1000)
check("back to following after a trick", P.state.mode == "follow")

-- Fetch and guard. (The dog can't be hurt here: a car on the street ahead would end the test.)
N.SET_ENTITY_INVINCIBLE(dog, true)
-- Fetch.
check("the ball is in the game", Nb.IS_MODEL_IN_CDIMAGE(joaat(P.BALL)))
local fetched = P.state.fetched or 0
check("throw the ball", P.fetch() and P.state.fetch ~= nil)
check("it runs for the ball", wait_until(function() return P.state.fetch and P.state.fetch.stage == "back" end, 15000),
  P.state.fetch and P.state.fetch.ball and string.format("%s, %.1f m from the ball, ball %.1f m above the dog, %.1f m from you",
    P.state.fetch.stage, dist(dog, P.state.fetch.ball),
    select(3, Nv.GET_ENTITY_COORDS(P.state.fetch.ball, true)) - select(3, Nv.GET_ENTITY_COORDS(dog, true)), dist(dog, me())))
check("and brings it back", wait_until(function() return (P.state.fetched or 0) > fetched end, 15000))
check("the ball is gone after", P.state.fetch == nil and P.state.mode == "follow")

-- Guard.
check("guard this spot", P.guard() and P.state.mode == "guard")
local gx, gy = Nv.GET_ENTITY_COORDS(dog, true)
x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 25.0, 0.0)
N.SET_ENTITY_COORDS(me(), x, y, z, false, false, false, false)
wait(4000)
local hx, hy = Nv.GET_ENTITY_COORDS(dog, true)
check("it guards (stays near the spot)", math.sqrt((hx - gx) ^ 2 + (hy - gy) ^ 2) < 13.0,
  string.format("%.1f m", math.sqrt((hx - gx) ^ 2 + (hy - gy) ^ 2)))
P.follow()
if not P.alive() then log("the dog died during fetch or guard") end
N.SET_ENTITY_INVINCIBLE(dog, false)
N.SET_ENTITY_COORDS(dog, x + 1.0, y, z, false, false, false, false)
wait(500)
local bv = P.state.bond
P.config.vet_seconds = 3
N.SET_ENTITY_HEALTH(dog, 0)
check("hurt badly: to the vet", wait_until(function() return P.state.dead_at ~= nil end, 3000))
check("it costs bond", P.state.bond == math.max(0, bv - 10), bv .. " -> " .. P.state.bond)
P.add_bond(bv - P.state.bond)
check("back from the vet", wait_until(function() return P.alive() and P.state.dead_at == nil end, 10000))

P.go_home()
check("sent home", not P.alive() and P.state.breed == 0)
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), false)
log("pet test done: " .. failures .. " failure(s)")
