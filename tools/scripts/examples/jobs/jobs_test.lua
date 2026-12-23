-- jobs_test.lua: one taxi fare and one paramedic call in Side Jobs, start to pay (the test moves the
-- car between the stops). Needs --gtav_scripts_test=true and the jobs folder in scripts/.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)

local J = require("jobs_shared")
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
local function cash()
  local stat = J.cash_stat()
  if not stat then return nil end
  local r = native.ref()
  N.STAT_GET_INT(stat, r, -1)
  return r:int()
end
-- Puts the player's car at a spot, held still (so it counts as stopped there).
local function park_at(car, x, y, z)
  N.FREEZE_ENTITY_POSITION(car, false)
  N.SET_ENTITY_COORDS(car, x, y, z + 0.5, false, false, false, false)
  N.SET_VEHICLE_FORWARD_SPEED(car, 0.0)
  N.FREEZE_ENTITY_POSITION(car, true)
end

wait(3000)
check("side jobs is running", J.menus ~= nil)
if not J.menus then log("jobs test done: 1 failure(s)") return end
local used = {"IS_VEHICLE_SEAT_FREE", "TASK_ENTER_VEHICLE", "SET_BLOCKING_OF_NON_TEMPORARY_EVENTS",
  "GET_SAFE_COORD_FOR_PED", "SET_BLIP_ROUTE", "SET_BLIP_ROUTE_COLOUR", "GET_NTH_CLOSEST_VEHICLE_NODE", "IS_PED_HUMAN",
  "IS_ENTITY_A_MISSION_ENTITY", "IS_PED_A_PLAYER", "TASK_TURN_PED_TO_FACE_ENTITY", "ADD_BLIP_FOR_COORD",
  "RESET_PED_RAGDOLL_TIMER", "SET_VEHICLE_AS_NO_LONGER_NEEDED"}
local missing = {}
for _, n in ipairs(used) do if not native.exists(n) then missing[#missing + 1] = n end end
check("every command Side Jobs uses exists", #missing == 0, table.concat(missing, " "))
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), true)
local start_cash = cash()

-- Taxi: a four-door car, a fare, the ride, the pay.
local model = joaat("TAXI")
N.REQUEST_MODEL(model)
wait_until(function() return Nb.HAS_MODEL_LOADED(model) end, 5000)
local x, y, z = Nv.GET_ENTITY_COORDS(me(), true)
local car = N.CREATE_VEHICLE(model, x + 4.0, y, z, 0.0, false, false)
N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
N.SET_PED_INTO_VEHICLE(me(), car, -1)
wait_until(function() return Nb.IS_PED_IN_VEHICLE(me(), car, false) end, 3000)
J.start("taxi")
check("taxi: a passenger is found", wait_until(function() local j = J.job() return j and j.stage == "pickup" end, 20000))
local j = J.job()
if j and j.stage == "pickup" then
  local px, py, pz = Nv.GET_ENTITY_COORDS(j.ped, true)
  park_at(car, px + 3.0, py, pz)
  check("taxi: the passenger gets in", wait_until(function() local k = J.job() return k and k.stage == "ride" end, 25000),
    J.job() and J.job().stage)
  local k = J.job()
  check("taxi: they sit in the back", k and k.seat and k.seat >= 1, k and k.seat)
  j = J.job()
  if j and j.stage == "ride" then
    check("taxi: a destination far enough away", j.distance and j.distance > 400.0, j.distance)
    local before = J.stats.earned
    park_at(car, j.x, j.y, j.z)
    check("taxi: dropped off and paid", wait_until(function() return J.stats.fares == 1 end, 10000) and J.stats.earned > before,
      J.stats.earned)
  end
end
J.stop_job()
N.FREEZE_ENTITY_POSITION(car, false)
N.SET_ENTITY_COORDS(car, x + 4.0, y, z, false, false, false, false)
N.SET_PED_INTO_VEHICLE(me(), car, -1)
wait(1000)

-- Paramedic: the menu's ambulance, a patient, the hospital.
N.TASK_LEAVE_VEHICLE(me(), car, 16)
wait(2000)
N.DELETE_VEHICLE(native.ref(car))
local amb = J.get_ambulance()
check("paramedic: an ambulance with the player in it", amb and Nb.IS_PED_IN_VEHICLE(me(), amb, false))
if amb then
  J.start("medic")
  check("paramedic: a patient is down", wait_until(function() local k = J.job() return k and k.stage == "pickup" end, 15000))
  j = J.job()
  if j and j.stage == "pickup" then
    local px, py, pz = Nv.GET_ENTITY_COORDS(j.ped, true)
    park_at(amb, px + 3.0, py, pz)
    check("paramedic: the patient is loaded", wait_until(function() local k = J.job() return k and k.stage == "hospital" end, 10000))
    j = J.job()
    if j and j.stage == "hospital" then
      check("paramedic: the patient rides along", Nb.IS_PED_IN_VEHICLE(j.ped, amb, false))
      park_at(amb, j.x, j.y, j.z)
      check("paramedic: delivered and paid", wait_until(function() return J.stats.patients == 1 end, 10000))
    end
  end
  J.stop_job()
  N.FREEZE_ENTITY_POSITION(amb, false)
end

-- The newer jobs (each moves the vehicle to its goal).
local function job() return J.job() end
local function stage_is(st, ms) return wait_until(function() return job() and job().stage == st end, ms or 15000) end
local function put(v, x, y, z, h)
  N.SET_ENTITY_COORDS(v, x, y, z, false, false, false, false)
  if h then N.SET_ENTITY_HEADING(v, h) end
  N.SET_VEHICLE_FORWARD_SPEED(v, 0.0)
end
local function earned_since(e0, ms) return wait_until(function() return J.stats.earned > e0 end, ms or 8000) end

-- Towing.
local truck = J.get_vehicle(J.TOW_TRUCKS)
check("tow: a tow truck", truck ~= nil and Nb.IS_PED_IN_VEHICLE(me(), truck, false))
if truck then
  J.start("tow")
  check("tow: a broken-down car", stage_is("hook"))
  if job() and job().car then
    local car = job().car
    local cx, cy, cz = Nv.GET_ENTITY_COORDS(car, true)
    local ch = Nf.GET_ENTITY_HEADING(car)
    -- The truck just in front of the car, facing away from it: its hook right at the car.
    local fx, fy = -math.sin(math.rad(ch)), math.cos(math.rad(ch))
    put(truck, cx + fx * 7.0, cy + fy * 7.0, cz + 0.5, ch)
    check("tow: hooked", stage_is("impound", 6000), job() and job().stage)
    if job() and job().stage == "impound" then
      local e0 = J.stats.earned
      put(truck, J.IMPOUND[1], J.IMPOUND[2], J.IMPOUND[3] + 0.5)
      wait(300)  -- (the towed car comes along)
      check("tow: paid at the impound", earned_since(e0) or (J.stats.tows or 0) > 0, job() and job().stage)
    end
  end
  J.stop_job()
  N.TASK_LEAVE_VEHICLE(me(), truck, 16) wait(1500)
end

-- Firefighter.
N.SET_ENTITY_COORDS(me(), x, y, z, false, false, false, false)
local ftruck = J.get_vehicle(J.FIRE_TRUCKS)
check("fire: a fire truck", ftruck ~= nil)
if ftruck then
  J.start("fire")
  check("fire: a call", stage_is("fire"))
  if job() and job().fire_at then
    local f = job().fire_at
    put(ftruck, f[1] + 30.0, f[2], f[3] + 1.0)
    check("fire: lit when you arrive", wait_until(function() return job() and job().lit end, 4000))
    wait(1500)
    check("fire: it burns", N.GET_NUMBER_OF_FIRES_IN_RANGE(f[1], f[2], f[3], 12.0) > 0)
    local e0 = J.stats.earned
    N.STOP_FIRE_IN_RANGE(f[1], f[2], f[3], 20.0)
    if job() and Nb.DOES_ENTITY_EXIST(job().cars[1]) then N.STOP_ENTITY_FIRE(job().cars[1]) end
    check("fire: put out and paid", earned_since(e0) and (J.stats.fires or 0) == 1)
  end
  J.stop_job()
  N.TASK_LEAVE_VEHICLE(me(), ftruck, 16) wait(1500)
end

-- Deliveries.
N.SET_ENTITY_COORDS(me(), x, y, z, false, false, false, false)
local van = J.get_vehicle(J.DELIVERY_VANS)
check("delivery: a van", van ~= nil)
if van then
  J.start("delivery")
  check("delivery: a round of three", stage_is("drop") and job().left == 3)
  for i = 1, 3 do
    if job() and job().drops then
      local d = job().drops[i]
      put(van, d[1], d[2], d[3] + 0.5)
      N.FREEZE_ENTITY_POSITION(van, true)
      wait_until(function() return not job() or job().left == nil or job().left < 4 - i end, 6000)
      N.FREEZE_ENTITY_POSITION(van, false)
    end
  end
  check("delivery: all three, and the round counts", (J.stats.rounds or 0) == 1, J.stats.rounds)
  J.stop_job()
  N.TASK_LEAVE_VEHICLE(me(), van, 16) wait(1500)
end

-- Flight school.
N.SET_ENTITY_COORDS(me(), x, y, z, false, false, false, false)
wait(500)
local heli = J.get_vehicle({"MAVERICK", "FROGGER"}, "here")
check("flight: a helicopter", heli ~= nil)
if heli then
  J.start("flight")
  check("flight: six rings", stage_is("ring") and #job().rings == 7)
  if job() and job().rings then
    local rings = job().rings
    for i = 1, 6 do
      put(heli, rings[i][1], rings[i][2], rings[i][3])
      wait_until(function() return not job() or job().ring > i end, 3000)
    end
    check("flight: through every ring", job() and job().ring == 7, job() and job().ring)
    local e0 = J.stats.earned
    local g = rings[7]
    put(heli, g[1], g[2], g[3] + 0.5)
    N.SET_VEHICLE_ON_GROUND_PROPERLY(heli)
    check("flight: landed and paid", earned_since(e0, 10000) and (J.stats.flights or 0) == 1)
  end
  J.stop_job()
  N.TASK_LEAVE_VEHICLE(me(), heli, 16) wait(2500)
end

-- Train driver.
N.SET_ENTITY_COORDS(me(), x, y, z, false, false, false, false)
wait(500)
local absent = {}
for _, n in ipairs(J.TRAIN_MODELS) do if not Nb.IS_MODEL_IN_CDIMAGE(joaat(n)) then absent[#absent + 1] = n end end
check("train: the train models are in the game", #absent == 0, table.concat(absent, " "))
J.start("train")
check("train: a train, with you driving", stage_is("drive", 10000) and job().train and Nb.IS_PED_IN_VEHICLE(me(), job().train, false))
if job() and job().train then
  local tr = job().train
  local tx, ty = Nv.GET_ENTITY_COORDS(tr, true)
  job().train_speed = 12.0
  wait(3000)
  local nx, ny = Nv.GET_ENTITY_COORDS(tr, true)
  check("train: it runs", math.sqrt((nx - tx) ^ 2 + (ny - ty) ^ 2) > 10.0, string.format("%.1f m", math.sqrt((nx - tx) ^ 2 + (ny - ty) ^ 2)))
  local e0 = J.stats.earned
  job().train_speed = 0.0
  job().travelled = job().station_at - 10.0
  check("train: a stop at the station pays", earned_since(e0, 4000) and (J.stats.stations or 0) == 1)
  J.stop_job()
  check("train: gone when the job stops", wait_until(function() return not Nb.DOES_ENTITY_EXIST(tr) end, 3000))
end
N.SET_ENTITY_COORDS(me(), x, y, z, false, false, false, false)

if start_cash then
  check("money was paid to the character", cash() > start_cash, start_cash .. " -> " .. cash())
  N.STAT_SET_INT(J.cash_stat(), start_cash, true)  -- put it back
end
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), false)
-- Career: ranks pay more, a streak adds 5% a job, stopping shows the shift.
J.start("medic")
J.career.medic = {done = 4, earned = 0}
local a = J.pay(100, "Test call", "medic")
check("a trainee gets the base pay", a == 100, a)
check("five done: promoted to Regular", J.rank_of("medic")[2] == "Regular", J.rank_of("medic")[2])
local b = J.pay(100, "Test call", "medic")
check("Regular pay plus a streak of one", b == 115, b)
check("the streak counts", J.shift.streak == 2 and J.shift.best == 2, J.shift.streak)
J.rebuild_career()
J.stop_job()
check("stopping shows the shift", J.last_shift and J.last_shift.jobs == 2 and J.last_shift.earned == 215,
  J.last_shift and (J.last_shift.jobs .. " " .. J.last_shift.earned))
check("and starts a new one", J.shift.jobs == 0 and J.shift.streak == 0)
log("jobs test done: " .. failures .. " failure(s)")
