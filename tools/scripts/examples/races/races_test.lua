-- races_test.lua: checks Street Races: rival cars are in the 360 data, every track point is near a
-- road, recording a track, a race on it (grid, countdown, rivals driving, checkpoints, finish, prize,
-- best time), laps, and a DNF. The money it moves is put back. Needs --gtav_scripts_test=true.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)

local R = require("races_shared")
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

wait(3000)
check("street races is running", R.menus ~= nil)
if not R.menus then log("races test done: 1 failure(s)") return end
local used = {"CREATE_CHECKPOINT", "DELETE_CHECKPOINT", "SET_CHECKPOINT_CYLINDER_HEIGHT", "GET_CLOSEST_VEHICLE_NODE",
  "CREATE_PED_INSIDE_VEHICLE", "SET_DRIVER_ABILITY", "SET_DRIVER_AGGRESSIVENESS",
  "SET_DRIVER_RACING_MODIFIER", "SET_VEHICLE_IS_RACING", "TASK_VEHICLE_DRIVE_WANDER", "REQUEST_COLLISION_AT_COORD",
  "TASK_VEHICLE_DRIVE_TO_COORD_LONGRANGE", "TASK_VEHICLE_DRIVE_TO_COORD", "SET_DRIVE_TASK_CRUISE_SPEED",
  "SET_VEHICLE_FORWARD_SPEED", "GET_ENTITY_SPEED_VECTOR", "SET_ENTITY_ALPHA", "SET_ENTITY_COORDS_NO_OFFSET",
  "TASK_VEHICLE_TEMP_ACTION", "LOAD_ALL_PATH_NODES", "ARE_NODES_LOADED_FOR_AREA",
  "SET_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME", "SET_PLAYER_WANTED_LEVEL", "SET_ENTITY_COLLISION"}
local missing = {}
for _, n in ipairs(used) do if not native.exists(n) then missing[#missing + 1] = n end end
check("every command Street Races uses exists", #missing == 0, table.concat(missing, " "))
local absent = {}
for _, m in ipairs(R.RIVAL_CARS) do if not Nb.IS_MODEL_IN_CDIMAGE(joaat(m)) then absent[#absent + 1] = m end end
check("every rival car is in the game", #absent == 0, table.concat(absent, " "))
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), true)
local x0, y0, z0 = Nv.GET_ENTITY_COORDS(me(), true)
local x, y, z
local start_cash = R.cash()

-- Every built-in track point is near a road.
local off = {}
for ti = 1, 4 do
  local t = R.TRACKS[ti]
  for i, p in ipairs(t.points) do
    N.SET_ENTITY_COORDS(me(), p[1], p[2], p[3] + 2.0, false, false, false, false)
    wait(1500)
    wait_until(function()
      N.LOAD_ALL_PATH_NODES(true)
      return Nb.ARE_NODES_LOADED_FOR_AREA(p[1] - 150, p[2] - 150, p[1] + 150, p[2] + 150)
    end, 5000)
    local pos = native.ref()
    local d = 999
    if Nb.GET_CLOSEST_VEHICLE_NODE(p[1], p[2], p[3], pos, 1, 3.0, 0) then
      local x, y = pos:vec()
      d = math.sqrt((x - p[1]) ^ 2 + (y - p[2]) ^ 2)
    end
    if d > 40 then off[#off + 1] = string.format("%s#%d(%.0f m)", t.id, i, d) end
  end
end
check("every track point is within 40 m of a road", #off == 0, table.concat(off, " "))
N.SET_ENTITY_COORDS(me(), x0, y0, z0, false, false, false, false)
wait(2000)

-- A car, and a recorded track: three checkpoints 60 m apart.
local m = joaat("BUFFALO")
N.REQUEST_MODEL(m)
wait_until(function() return Nb.HAS_MODEL_LOADED(m) end, 5000)
local car = N.CREATE_VEHICLE(m, x0, y0, z0 + 1.0, 0.0, false, false)
N.SET_MODEL_AS_NO_LONGER_NEEDED(m)
N.SET_PED_INTO_VEHICLE(me(), car, -1)
wait(500)
R.start_recording()
for i = 0, 2 do
  N.SET_ENTITY_COORDS(car, x0 + i * 60.0, y0, z0 + 1.0, false, false, false, false)
  wait(300)
  R.add_point()
end
check("record a track", R.save_recording(1) and #R.TRACKS[5].points == 3, R.saved_track)

local function drive_through()
  local r = R.race()
  while R.race() and r.next <= #r.points * r.laps + 1 do
    local p = r.points[(r.next - 1) % #r.points + 1]
    N.SET_ENTITY_COORDS(car, p[1], p[2], p[3] + 0.5, false, false, false, false)
    wait(400)
  end
end

-- Race 1: two rivals, $500 entry.
R.add_cash(5000)
local c0 = R.cash()
R.setup.mode, R.setup.track, R.setup.rivals, R.setup.fee, R.setup.bet = R.RACE, 5, 2, 2, 1
R.setup.laps, R.setup.traffic, R.setup.cops, R.setup.boost, R.setup.skill = 1, 1, false, true, 2
local career0 = {races = R.career.races, wins = R.career.wins, rep = R.career.rep}
check("start a race", R.start_race() and R.race() and #R.race().rivals == 2, R.race() and #R.race().rivals)
if R.race() then
  check("the entry fee is paid", R.cash() == c0 - 500, c0 .. " -> " .. R.cash())
  check("the countdown holds everyone", R.race().stage == "grid")
  check("go", wait_until(function() return R.race() and R.race().stage == "racing" end, 6000))
  local start = {}
  for i, r in ipairs(R.race().rivals) do start[i] = {Nv.GET_ENTITY_COORDS(r.car, true)} end
  -- (until every rival has moved off: a wedged one is rescued after three 3 s checks; the
  -- track is short, so the player goes through as soon as they have)
  local moved, least = 0, 1e9
  wait_until(function()
    moved, least = 0, 1e9
    for i, r in ipairs(R.race().rivals) do
      local nx, ny = Nv.GET_ENTITY_COORDS(r.car, true)
      local d = math.sqrt((nx - start[i][1]) ^ 2 + (ny - start[i][2]) ^ 2)
      least = math.min(least, d)
      if d > 15.0 then moved = moved + 1 end
    end
    return moved == #start
  end, 16000)
  if moved < #start then
    for i, r in ipairs(R.race().rivals) do
      log(string.format("rival %d: in car %s, dead %s, speed %.1f, engine %s, task %d, stuck %s, next %d", i,
        tostring(Nb.IS_PED_IN_VEHICLE(r.ped, r.car, false)), tostring(Nb.IS_ENTITY_DEAD(r.ped)),
        Nf.GET_ENTITY_SPEED(r.car), tostring(Nb.GET_IS_VEHICLE_ENGINE_RUNNING(r.car)),
        N.GET_SCRIPT_TASK_STATUS(r.ped, 0x21D33957), tostring(r.stuck), r.next))
    end
  end
  check("every rival drives", #start > 0 and moved == #start, string.format("%d of %d, least %.1f m", moved, #start, least))
  check("a position is shown", R.position() ~= nil, R.position())
  drive_through()
  check("finished first", R.race() == nil and R.last_result and R.last_result.place == 1, R.last_result and R.last_result.place)
  check("the prize is paid (3x the fee)", R.cash() == c0 - 500 + 1500, R.cash() - c0)
  check("a best time is kept", R.last_best and R.last_best > 0, R.last_best)
  check("and the run as a ghost", R.ghost_saved == true)
  check("a results board", R.board and #R.board.rows == 3 and R.board.rows[1][2] == "You",
    R.board and (#R.board.rows .. " rows, first " .. tostring(R.board.rows[1][2])))
end

local function state()
  local p = N.PLAYER_PED_ID()
  return string.format("in a car %s, driver %s, car alive %s, cash %d, notice %s", tostring(Nb.IS_PED_IN_ANY_VEHICLE(p, false)),
    tostring(Nb.IS_PED_IN_ANY_VEHICLE(p, false) and N.GET_PED_IN_VEHICLE_SEAT(N.GET_VEHICLE_PED_IS_IN(p, false), -1) == p),
    tostring(Nb.DOES_ENTITY_EXIST(car) and not Nb.IS_ENTITY_DEAD(car)), R.cash(), tostring(R.last_notice))
end
log("after the first race: " .. state())
-- A time trial on the same track, started by the mod (its storage has the ghost and splits).
R.setup.mode = R.TRIAL
R.in_mod(R.start_race)
check("start a time trial", wait_until(function() return R.race() and R.race().stage == "racing" end, 9000), state())
if R.race() then
  local r = R.race()
  check("no rivals", #r.rivals == 0)
  check("medal times", r.medals and r.medals[1] < r.medals[2] and r.medals[2] < r.medals[3],
    r.medals and table.concat(r.medals, " "))
  check("the ghost of the best run", r.ghost and Nb.DOES_ENTITY_EXIST(r.ghost.car))
  -- Boost: rolling at 15 m/s, hold Left Shift for a second.
  local p = r.points[1]
  -- (In clear air 30 m up: nothing to run into on whatever street the test started on.)
  N.SET_ENTITY_COORDS(car, p[1], p[2], p[3] + 30.0, false, false, false, false)
  N.SET_ENTITY_HEADING(car, (math.deg(math.atan(p[1] - r.points[2][1], r.points[2][2] - p[2])) + 360) % 360)
  N.SET_VEHICLE_FORWARD_SPEED(car, 15.0)
  wait(0)
  local sp0 = Nf.GET_ENTITY_SPEED(car)
  key.inject("Left Shift", true)
  wait(700)
  local sp = Nf.GET_ENTITY_SPEED(car)
  key.inject("Left Shift", false)
  check("boost speeds you up", sp > sp0 + 10.0 and r.boost < 0.9,
    string.format("%.1f -> %.1f m/s, boost %.2f", sp0, sp, r.boost or -1))
  N.SET_ENTITY_COORDS(car, p[1], p[2], p[3] + 0.5, false, false, false, false)
  N.SET_VEHICLE_FORWARD_SPEED(car, 0.0)
  wait(300)
  -- The first checkpoint shows the split against the best run.
  local q = r.points[2]
  N.SET_ENTITY_COORDS(car, q[1], q[2], q[3] + 0.5, false, false, false, false)
  wait(400)
  check("a split time", r.split_text ~= nil, r.split_text)
  drive_through()
  check("time trial finished", R.last_result and R.last_result.place == 1)
  check("a gold medal (a teleported run is quick)", R.last_medal == 1, R.last_medal)
end

-- Knockout with cops and a side bet: three racers, three checkpoints, so one is out at each.
R.setup.mode, R.setup.rivals, R.setup.fee, R.setup.bet, R.setup.cops, R.setup.traffic = R.KNOCKOUT, 2, 2, 2, true, 3
local c1 = R.cash()
check("start a knockout", R.start_race(), state())
check("knockout: go", wait_until(function() return R.race() and R.race().stage == "racing" end, 6000))
if R.race() then
  local r = R.race()
  wait(300)
  check("cops are on you", N.GET_PLAYER_WANTED_LEVEL(N.PLAYER_ID()) >= 1, N.GET_PLAYER_WANTED_LEVEL(N.PLAYER_ID()))
  local q = r.points[2]
  N.SET_ENTITY_COORDS(car, q[1], q[2], q[3] + 0.5, false, false, false, false)
  wait(400)
  local out = 0
  for _, rv in ipairs(r.rivals) do if rv.out then out = out + 1 end end
  check("the last racer is knocked out", out == 1, out)
  drive_through()
  check("last one standing wins", R.last_result and R.last_result.place == 1, R.last_result and R.last_result.place)
  -- Fee 500 and bet 1000 paid; the prize (3x the fee) doubled by the cops, and the bet paid double.
  check("knockout pays: prize doubled, bet doubled", R.cash() == c1 - 1500 + 3000 + 2000, R.cash() - c1)
end
N.SET_PLAYER_WANTED_LEVEL(N.PLAYER_ID(), 0, false)
N.SET_PLAYER_WANTED_LEVEL_NOW(N.PLAYER_ID(), false)
R.setup.mode, R.setup.fee, R.setup.bet, R.setup.cops, R.setup.traffic = R.RACE, 2, 1, false, 1
check("your record counts the races", R.career.races >= career0.races + 2 and R.career.wins >= career0.wins + 2
  and R.career.rep > career0.rep, string.format("races %d wins %d rep %d", R.career.races, R.career.wins, R.career.rep))

-- Race 2: the same track as two laps, no rivals' help needed.
R.TRACKS[5].laps = 2
R.setup.rivals, R.setup.fee = 1, 1
check("start a two-lap race", R.start_race())
wait_until(function() return R.race() and R.race().stage == "racing" end, 6000)
local reached = 0
if R.race() then
  local r = R.race()
  local tries = 0
  while R.race() and tries < 30 do
    reached = math.max(reached, r.next)
    local p = r.points[(r.next - 1) % #r.points + 1]
    N.SET_ENTITY_COORDS(car, p[1], p[2], p[3] + 0.5, false, false, false, false)
    wait(400)
    tries = tries + 1
  end
  reached = r.next - 1  -- the last checkpoint passed
end
check("two laps: six checkpoints, ending back at the start line", R.race() == nil and reached == 7, reached)
R.TRACKS[5].laps = 1

-- Race 3: out of the car for 10 s is a DNF.
check("start a third race", R.start_race())
check("it runs", wait_until(function() return R.race() and R.race().stage == "racing" end, 6000))
x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(car, 4.0, 0.0, 0.0)
N.CLEAR_PED_TASKS_IMMEDIATELY(me())  -- (out of the seat; moving a seated ped moves the car)
N.SET_ENTITY_COORDS(me(), x, y, z, false, false, false, false)
check("out of the car", not Nb.IS_PED_IN_ANY_VEHICLE(me(), false))
local seen = ""
local over = wait_until(function()
  local r = R.race()
  if r then seen = string.format("stage=%s out_since=%s in_car=%s", r.stage, tostring(r.out_since),
    tostring(Nb.IS_PED_IN_ANY_VEHICLE(me(), false))) end
  return r == nil
end, 14000)
check("out of the car: DNF", over and R.last_result.place == nil,
  string.format("over=%s place=%s last seen %s", tostring(over), tostring(R.last_result and R.last_result.place), seen))

-- A random sprint from here: road points, about the length asked for.
N.SET_ENTITY_COORDS(car, x0, y0, z0 + 1.0, false, false, false, false)
wait(1500)
local pts, len = R.gen_route(x0, y0, z0, Nf.GET_ENTITY_HEADING(car), 1000)
check("a random sprint", #pts >= 4 and len >= 800, string.format("%d points, %.0f m", #pts, len))

-- Challenge the car ahead: a driver 10 m in front.
local cm, dm = joaat("SULTAN"), joaat("A_M_Y_STLAT_01")
N.REQUEST_MODEL(cm) N.REQUEST_MODEL(dm)
wait_until(function() return Nb.HAS_MODEL_LOADED(cm) and Nb.HAS_MODEL_LOADED(dm) end, 5000)
N.SET_ENTITY_COORDS(me(), x0, y0, z0 + 1.0, false, false, false, false)
wait(300)
if not Nb.IS_PED_IN_VEHICLE(me(), car, false) then N.SET_PED_INTO_VEHICLE(me(), car, -1) wait(300) end
x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(car, 0.0, 10.0, 0.0)
local other = N.CREATE_VEHICLE(cm, x, y, z, Nf.GET_ENTITY_HEADING(car), false, false)
local driver = N.CREATE_PED_INSIDE_VEHICLE(other, 4, dm, -1, false, false)
wait(500)
check("challenge the car ahead", R.challenge() and R.race() and #R.race().rivals == 1 and R.race().rivals[1].car == other)
if R.race() then
  check("a rolling start", R.race().rolling == true)
  R.finish("dnf")
  check("and quit", R.race() == nil and R.last_result.result == "dnf")
end
if Nb.DOES_ENTITY_EXIST(driver) then N.DELETE_PED(native.ref(driver)) end
if Nb.DOES_ENTITY_EXIST(other) then N.DELETE_VEHICLE(native.ref(other)) end

-- Put things back.
R.add_cash(start_cash - R.cash())
R.cleanup()
N.DELETE_VEHICLE(native.ref(car))
N.SET_ENTITY_COORDS(me(), x0, y0, z0, false, false, false, false)
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), false)
log("races test done: " .. failures .. " failure(s)")
