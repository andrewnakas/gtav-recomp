-- Side Jobs: taxi fares, paramedic calls, towing, firefighting, deliveries, flight school and train
-- driving, an original example mod in the spirit of the popular PC job scripts. (The newer five are
-- described in NOTES.md and above each of them below.)
--
-- ` (the key left of 1) opens the menu: start or stop a job, get an ambulance. Change it in
-- `config` below; the menu is also in the controller's Mods menu.
--   Taxi       in any car with a free back seat. A passenger waits nearby (blue blip): stop next to
--              them, take them where they ask (yellow route), stop there. Fare by distance, and a
--              tip for a quick ride. The next fare comes by itself until you stop the job.
--   Paramedic  in an ambulance. Someone is hurt somewhere near (red blip and a timer): get there,
--              stop, they are loaded in, then drive to the nearest hospital before the timer runs
--              out. Pay by distance, plus a bonus for time left.
-- Career: every job has a rank (Trainee, Regular, Seasoned, Expert, Legend: 0, 5, 15, 30, 50 jobs
-- done, saved) that pays more, up to 60% more. A streak of jobs in one shift without a miss adds 5%
-- each, up to 50%; a missed one (a passenger giving up, a patient lost, a fire spreading) ends it.
-- Stopping shows the shift's summary.
-- Money goes to the character you are playing (this changes your save, as buying something would).

local Menu = require("menu")
local ui = require("ui")
local J = require("jobs_shared")

local config = {menu_key = "Grave", pickup_radius = 10.0, dropoff_radius = 20.0}

local DESTINATIONS = {
  {"the airport", -1037.0, -2737.0, 20.0}, {"Del Perro Pier", -1653.0, -948.0, 7.0},
  {"the Vinewood Bowl", 686.0, 577.0, 130.0}, {"Maze Bank Tower", -66.0, -797.0, 44.0},
  {"Rockford Plaza", -158.0, -165.0, 44.0}, {"Vespucci Beach", -1180.0, -1525.0, 4.0},
  {"Mirror Park", 1060.0, -720.0, 57.0}, {"the Diamond area", 925.0, 47.0, 80.0},
  {"Legion Square", 195.0, -934.0, 30.0}, {"the Observatory", -411.0, 1173.0, 325.0},
  {"Chumash", -3170.0, 1100.0, 20.0}, {"La Mesa", 750.0, -1100.0, 22.0},
}
local HOSPITALS = {
  {"Pillbox Hill Medical", 298.0, -584.0, 43.0}, {"Central Los Santos Medical", 340.0, -1396.0, 32.0},
  {"Mount Zonah Medical", -449.0, -340.0, 34.0}, {"St Fiacre Hospital", 1151.0, -1529.0, 35.0},
  {"Sandy Shores Medical", 1839.0, 3672.0, 34.0}, {"Paleto Bay Medical", -247.0, 6331.0, 32.0},
}
local PATIENT_MODELS = {"A_M_Y_BUSINESS_01", "A_F_Y_TOURIST_01", "A_M_M_SKATER_01", "A_F_Y_HIPSTER_01", "A_M_Y_HIPSTER_01"}

local job = nil   -- {kind, stage, ped, blip, x, y, z, place, deadline, started, distance}
local stats = {fares = 0, patients = 0, earned = 0}
J.config, J.stats = config, stats

--- career -----------------------------------------------------------------------------------------

local KINDS = {{"taxi", "Taxi"}, {"medic", "Paramedic"}, {"tow", "Towing"}, {"fire", "Firefighter"},
  {"delivery", "Deliveries"}, {"flight", "Flight school"}, {"train", "Train driver"}}
local RANKS = {{0, "Trainee", 1.0}, {5, "Regular", 1.1}, {15, "Seasoned", 1.25}, {30, "Expert", 1.4}, {50, "Legend", 1.6}}
local career = {}  -- kind -> {done, earned}
for line in storage.get("career", ""):gmatch("[^;]+") do
  local k, d, e = line:match("(%w+)=(%d+):(%d+)")
  if k then career[k] = {done = tonumber(d), earned = tonumber(e)} end
end
local function save_career()
  local parts = {}
  for _, k in ipairs(KINDS) do
    local c = career[k[1]]
    if c then parts[#parts + 1] = string.format("%s=%d:%d", k[1], c.done, c.earned) end
  end
  storage.set("career", table.concat(parts, ";"))
end
local function rank_of(kind)
  local done = career[kind] and career[kind].done or 0
  local r = RANKS[1]
  for _, rk in ipairs(RANKS) do if done >= rk[1] then r = rk end end
  return r, done
end
local shift = {jobs = 0, earned = 0, streak = 0, best = 0}
J.career, J.RANKS, J.rank_of, J.shift = career, RANKS, rank_of, shift
local function streak_bonus() return math.min(0.5, 0.05 * shift.streak) end
J.streak_bonus = streak_bonus
J.job = function() return job end

local function me() return N.PLAYER_PED_ID() end
local function notify(text)
  N.BEGIN_TEXT_COMMAND_THEFEED_POST("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(text)
  N.END_TEXT_COMMAND_THEFEED_POST_TICKER(false, false)
end
local function vehicle()
  local p = me()
  if not Nb.IS_PED_IN_ANY_VEHICLE(p, false) then return nil end
  local v = N.GET_VEHICLE_PED_IS_IN(p, false)
  if N.GET_PED_IN_VEHICLE_SEAT(v, -1) ~= p then return nil end
  return v
end
local function dist2d(x1, y1, x2, y2) return math.sqrt((x1 - x2) ^ 2 + (y1 - y2) ^ 2) end

local CHARACTERS = {[0x0D7114C9] = 0, [0x9B22DBAF] = 1, [0x9B810FA2] = 2}  -- Michael, Franklin, Trevor
local function cash_stat()
  local c = CHARACTERS[N.GET_ENTITY_MODEL(me()) & 0xFFFFFFFF]
  return c and joaat("SP" .. c .. "_TOTAL_CASH") or nil
end
local function pay(amount, why, kind)
  kind = kind or (job and job.kind)
  local rank = kind and rank_of(kind) or RANKS[1]
  local bonus = streak_bonus()
  amount = math.floor(amount * (rank[3] + bonus) + 0.5)
  if job then job.paid = true end
  local stat = cash_stat()
  if stat then
    local r = native.ref()
    N.STAT_GET_INT(stat, r, -1)
    N.STAT_SET_INT(stat, r:int() + amount, true)
  end
  stats.earned = stats.earned + amount
  if kind then
    local c = career[kind] or {done = 0, earned = 0}
    career[kind] = c
    local before = rank_of(kind)
    c.done, c.earned = c.done + 1, c.earned + amount
    save_career()
    shift.jobs, shift.earned, shift.streak = shift.jobs + 1, shift.earned + amount, shift.streak + 1
    shift.best = math.max(shift.best, shift.streak)
    local after = rank_of(kind)
    if after ~= before then
      notify(string.format("~y~Promoted:~s~ %s (pay x%.2f)", after[2], after[3]))
      N.PLAY_SOUND_FRONTEND(-1, "RANK_UP", "HUD_AWARDS", true)
    end
  end
  notify(string.format("%s: ~g~$%d~s~%s", why, amount, shift.streak > 1 and string.format("  (streak %d)", shift.streak) or ""))
  N.PLAY_SOUND_FRONTEND(-1, "PICK_UP", "HUD_FRONTEND_DEFAULT_SOUNDSET", true)
  return amount
end
J.cash_stat = cash_stat
J.pay = pay

local function road_near(x, y, z)
  local pos = native.ref()
  if Nb.GET_NTH_CLOSEST_VEHICLE_NODE(x, y, z, 1, pos, 1, 3.0, 0) then return pos:vec() end
  return x, y, z
end
local function set_target(x, y, z, colour, name)
  if job.blip then N.REMOVE_BLIP(native.ref(job.blip)) end
  job.blip = N.ADD_BLIP_FOR_COORD(x, y, z)
  N.SET_BLIP_COLOUR(job.blip, colour)
  N.SET_BLIP_ROUTE(job.blip, true)
  N.SET_BLIP_ROUTE_COLOUR(job.blip, colour)
  N.BEGIN_TEXT_COMMAND_SET_BLIP_NAME("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(name)
  N.END_TEXT_COMMAND_SET_BLIP_NAME(job.blip)
  job.x, job.y, job.z = x, y, z
end
-- A free passenger seat this car really has (back seats first). IS_VEHICLE_SEAT_FREE is also
-- true for seats a two-door car doesn't have.
local function free_seat(v)
  local passengers = N.GET_VEHICLE_MAX_NUMBER_OF_PASSENGERS(v)
  local order = passengers >= 3 and {1, 2, 0} or {0}
  for _, seat in ipairs(order) do
    if seat < passengers and Nb.IS_VEHICLE_SEAT_FREE(v, seat) then return seat end
  end
  return nil
end

--- ending -----------------------------------------------------------------------------------------

local function clear_job(keep_kind)
  if not job then return end
  -- A call that ends unpaid (not a job stopped from the menu) is a miss: the streak ends.
  if keep_kind and not job.paid and job.stage ~= "next" then
    if shift.streak > 1 then notify("~o~Streak over~s~") end
    shift.streak = 0
  end
  if job.blip then N.REMOVE_BLIP(native.ref(job.blip)) end
  if job.ped and Nb.DOES_ENTITY_EXIST(job.ped) then
    N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(job.ped, false)
    N.SET_PED_AS_NO_LONGER_NEEDED(native.ref(job.ped))
  end
  if job.cp then N.DELETE_CHECKPOINT(job.cp) end
  for _, f in ipairs(job.fires or {}) do N.REMOVE_SCRIPT_FIRE(f) end
  if job.fire_at then N.STOP_FIRE_IN_RANGE(job.fire_at[1], job.fire_at[2], job.fire_at[3], 15.0) end
  for _, c in ipairs(job.cars or {}) do
    if Nb.DOES_ENTITY_EXIST(c) then N.SET_VEHICLE_AS_NO_LONGER_NEEDED(native.ref(c)) end
  end
  local kind, train = job.kind, job.train
  job = nil
  if keep_kind then job = {kind = kind, stage = "next", next_at = game.time() + 5000, train = train} end
  if train and not keep_kind and Nb.DOES_ENTITY_EXIST(train) then
    if Nb.IS_PED_IN_VEHICLE(me(), train, false) then  -- step down beside it first
      local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(train, 4.0, 0.0, 0.0)
      N.SET_ENTITY_COORDS(me(), x, y, z, false, false, false, false)
    end
    N.DELETE_MISSION_TRAIN(native.ref(train))
  end
end
local function stop_job(why)
  if job and why then notify(why) end
  if job and shift.jobs > 0 then
    notify(string.format("Shift over: %d job%s, ~g~$%d~s~, best streak %d", shift.jobs, shift.jobs == 1 and "" or "s",
      shift.earned, shift.best))
  end
  J.last_shift = {jobs = shift.jobs, earned = shift.earned, best = shift.best}
  shift.jobs, shift.earned, shift.streak, shift.best = 0, 0, 0, 0
  clear_job(false)
end
J.stop_job = stop_job

--- taxi -------------------------------------------------------------------------------------------

local function find_passenger(v)
  local px, py = Nv.GET_ENTITY_COORDS(me(), true)
  local best, best_d
  for _, ped in ipairs(world.peds()) do
    if ped ~= me() and Nb.IS_PED_HUMAN(ped) and not Nb.IS_PED_A_PLAYER(ped) and not Nb.IS_ENTITY_DEAD(ped)
        and not Nb.IS_PED_IN_ANY_VEHICLE(ped, false) and not Nb.IS_ENTITY_A_MISSION_ENTITY(ped) then
      local x, y = Nv.GET_ENTITY_COORDS(ped, true)
      local d = dist2d(x, y, px, py)
      if d > 40.0 and d < 220.0 and (not best_d or d < best_d) then best, best_d = ped, d end
    end
  end
  return best
end

local function new_fare()
  local v = vehicle()
  if not v then stop_job("Taxi: get in a car to drive fares") return end
  if not free_seat(v) then stop_job("Taxi: this car has no free seat for a passenger") return end
  local ped = find_passenger(v)
  if not ped then job.next_at = game.time() + 3000 return end  -- nobody near: look again
  N.SET_ENTITY_AS_MISSION_ENTITY(ped, true, true)
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(ped, true)
  N.CLEAR_PED_TASKS(ped)
  N.TASK_TURN_PED_TO_FACE_ENTITY(ped, me(), -1)
  job.ped, job.stage = ped, "pickup"
  local x, y, z = Nv.GET_ENTITY_COORDS(ped, true)
  set_target(x, y, z, 3, "Passenger")
  notify("Taxi: a passenger is waiting (blue)")
end

local function taxi_update(v, px, py, speed)
  if job.stage == "pickup" then
    if not Nb.DOES_ENTITY_EXIST(job.ped) or Nb.IS_ENTITY_DEAD(job.ped) then clear_job(true) return end
    local x, y, z = Nv.GET_ENTITY_COORDS(job.ped, true)
    if dist2d(x, y, px, py) < config.pickup_radius and speed < 1.5 then
      local seat = free_seat(v)
      if not seat then stop_job("Taxi: no free seat") return end
      N.TASK_ENTER_VEHICLE(job.ped, v, 15000, seat, 1.0, 1, 0)
      job.stage, job.seat = "boarding", seat
      job.board_until = game.time() + 16000
      job.warp_at = game.time() + 10000
    end
  elseif job.stage == "boarding" then
    if Nb.IS_PED_IN_VEHICLE(job.ped, v, false) then
      local px2, py2, pz2 = Nv.GET_ENTITY_COORDS(me(), true)
      local choices = {}
      for _, d in ipairs(DESTINATIONS) do
        local dd = dist2d(d[2], d[3], px2, py2)
        if dd > 500.0 and dd < 3500.0 then choices[#choices + 1] = d end
      end
      local d = choices[math.random(math.max(1, #choices))] or DESTINATIONS[1]
      local x, y, z = road_near(d[2], d[3], d[4])
      set_target(x, y, z, 5, d[1])
      job.place, job.stage, job.started = d[1], "ride", game.time()
      job.distance = dist2d(x, y, px2, py2)
      notify("Taxi: \"Take me to " .. d[1] .. ", please.\"")
    elseif game.time() > job.warp_at and Nb.IS_VEHICLE_SEAT_FREE(v, job.seat) then
      -- Still outside after 10 s (blocked door, odd car): seat them if they are right by the car.
      local x, y = Nv.GET_ENTITY_COORDS(job.ped, true)
      if dist2d(x, y, px, py) < config.pickup_radius then N.SET_PED_INTO_VEHICLE(job.ped, v, job.seat) end
      job.warp_at = math.huge
    elseif game.time() > job.board_until then
      clear_job(true)  -- they gave up; the next one
    end
  elseif job.stage == "ride" then
    if not Nb.IS_PED_IN_VEHICLE(job.ped, v, false) then stop_job("Taxi: the passenger left") return end
    if dist2d(job.x, job.y, px, py) < config.dropoff_radius and speed < 2.0 then
      N.TASK_LEAVE_VEHICLE(job.ped, v, 0)
      local seconds = (game.time() - job.started) / 1000.0
      local fare = 10 + job.distance / 1000.0 * 35.0
      local expected = job.distance / 14.0 + 20.0
      local tip = seconds < expected and fare * 0.25 or 0
      stats.fares = stats.fares + 1
      pay(fare + tip, tip > 0 and "Taxi fare + tip" or "Taxi fare")
      clear_job(true)
    end
  end
end

--- paramedic --------------------------------------------------------------------------------------

local function new_patient()
  local v = vehicle()
  if not v or (N.GET_ENTITY_MODEL(v) & 0xFFFFFFFF) ~= (joaat("AMBULANCE") & 0xFFFFFFFF) then
    stop_job("Paramedic: get in an ambulance (the menu has one)")
    return
  end
  local px, py, pz = Nv.GET_ENTITY_COORDS(me(), true)
  local a, d = math.random() * 2 * math.pi, 250.0 + math.random() * 300.0
  local x, y, z = road_near(px + math.cos(a) * d, py + math.sin(a) * d, pz)
  local safe = native.ref()
  if Nb.GET_SAFE_COORD_FOR_PED(x, y, z, true, safe, 16) then x, y, z = safe:vec() end
  local model = joaat(PATIENT_MODELS[math.random(#PATIENT_MODELS)])
  N.REQUEST_MODEL(model)
  local t0 = game.time()
  while not Nb.HAS_MODEL_LOADED(model) and game.time() - t0 < 3000 do wait(0) end
  local ped = N.CREATE_PED(4, model, x, y, z, 0.0, true, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
  if ped == 0 then job.next_at = game.time() + 3000 return end
  N.SET_ENTITY_AS_MISSION_ENTITY(ped, true, true)
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(ped, true)
  N.SET_ENTITY_HEALTH(ped, 120)
  N.SET_PED_TO_RAGDOLL(ped, 10000, 10000, 0, false, false, false)
  job.ped, job.stage = ped, "pickup"
  job.deadline = game.time() + (30.0 + dist2d(x, y, px, py) / 9.0) * 1000
  set_target(x, y, z, 1, "Patient")
  notify("Paramedic: someone is hurt (red). Hurry!")
end

local function nearest_hospital(px, py)
  local best, best_d
  for _, h in ipairs(HOSPITALS) do
    local d = dist2d(h[2], h[3], px, py)
    if not best_d or d < best_d then best, best_d = h, d end
  end
  return best, best_d
end

local function medic_update(v, px, py, speed)
  local left = (job.deadline - game.time()) / 1000.0
  if left <= 0 then
    if job.ped and Nb.DOES_ENTITY_EXIST(job.ped) then N.SET_ENTITY_HEALTH(job.ped, 0) end
    notify("~r~Paramedic: the patient didn't make it~s~")
    clear_job(true)
    return
  end
  if job.stage == "pickup" then
    if not Nb.DOES_ENTITY_EXIST(job.ped) then clear_job(true) return end
    if Nb.IS_PED_RAGDOLL(job.ped) then N.RESET_PED_RAGDOLL_TIMER(job.ped) end
    local x, y = Nv.GET_ENTITY_COORDS(job.ped, true)
    if dist2d(x, y, px, py) < config.pickup_radius and speed < 1.5 then
      local seat = free_seat(v)
      if not seat then stop_job("Paramedic: no room in the ambulance") return end
      N.CLEAR_PED_TASKS_IMMEDIATELY(job.ped)
      N.SET_PED_INTO_VEHICLE(job.ped, v, seat)  -- loaded on a stretcher
      local h, hd = nearest_hospital(px, py)
      local hx, hy, hz = road_near(h[2], h[3], h[4])
      set_target(hx, hy, hz, 1, h[1])
      job.place, job.stage, job.distance = h[1], "hospital", hd
      job.deadline = game.time() + (25.0 + hd / 9.0) * 1000
      notify("Paramedic: patient on board. To " .. h[1] .. "!")
    end
  elseif job.stage == "hospital" then
    if dist2d(job.x, job.y, px, py) < config.dropoff_radius and speed < 2.0 then
      N.TASK_LEAVE_VEHICLE(job.ped, v, 0)
      stats.patients = stats.patients + 1
      pay(150 + job.distance / 1000.0 * 60.0 + left * 2.0, "Patient delivered")
      clear_job(true)
    end
  end
end

--- more jobs: towing, firefighter, deliveries, flight school, train driver -----------------------
-- Each kind has new() (set up the next call) and update(v, px, py, speed); its own entities are in
-- job.cars / job.fires / job.train, cleaned up by clear_job.

local function in_model(v, names)
  local m = N.GET_ENTITY_MODEL(v) & 0xFFFFFFFF
  for _, n in ipairs(names) do if m == (joaat(n) & 0xFFFFFFFF) then return true end end
  return false
end
local function load_model(name)
  local m = joaat(name)
  if not Nb.IS_MODEL_IN_CDIMAGE(m) then return nil end
  N.REQUEST_MODEL(m)
  local t0 = game.time()
  while not Nb.HAS_MODEL_LOADED(m) do
    if game.time() - t0 > 5000 then return nil end
    wait(0)
  end
  return m
end
-- A road point 'near'..'far' m away in a random direction.
local function road_away(near, far)
  local px, py, pz = Nv.GET_ENTITY_COORDS(me(), true)
  for _ = 1, 8 do
    local a, d = math.random() * 2 * math.pi, near + math.random() * (far - near)
    local x, y, z = road_near(px + math.cos(a) * d, py + math.sin(a) * d, pz)
    local dd = dist2d(x, y, px, py)
    if dd > near * 0.6 and dd < far * 1.5 then return x, y, z end
  end
  return road_near(px + near, py, pz)
end
J.road_away = road_away

local TOW_TRUCKS, FIRE_TRUCKS = {"TOWTRUCK", "TOWTRUCK2"}, {"FIRETRUK"}
local DELIVERY_VANS = {"BOXVILLE2", "BURRITO3", "SPEEDO", "PONY", "MULE", "BENSON"}
local IMPOUND = {409.0, -1623.0, 29.3}
J.IMPOUND = IMPOUND

-- Towing: a broken-down car somewhere near, hooked up and brought to the impound lot.
local function new_tow()
  local v = vehicle()
  if not v or not in_model(v, TOW_TRUCKS) then stop_job("Towing: get in a tow truck (the menu has one)") return end
  local m = load_model(({"ASEA", "PRIMO", "EMPEROR", "INGOT", "REGINA", "STANIER"})[math.random(6)])
  if not m then job.next_at = game.time() + 3000 return end
  local x, y, z = road_away(250, 600)
  local car = N.CREATE_VEHICLE(m, x, y, z, math.random(0, 359) + 0.0, false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(m)
  N.SET_ENTITY_AS_MISSION_ENTITY(car, true, true)
  N.SET_VEHICLE_ENGINE_HEALTH(car, 150.0)
  N.SET_VEHICLE_INDICATOR_LIGHTS(car, 0, true)
  N.SET_VEHICLE_INDICATOR_LIGHTS(car, 1, true)
  N.SET_VEHICLE_DOORS_LOCKED(car, 2)
  job.cars, job.car, job.stage = {car}, car, "hook"
  job.started = game.time()
  set_target(x, y, z, 5, "Broken-down car")
  notify("Towing: a car broke down (yellow). Back up to it to hook it.")
end
-- Hooked: the game's tow hook, or (when the hook doesn't take, as on some trucks) the car held
-- rigidly behind the truck.
local function hooked(v, car)
  return Nb.IS_VEHICLE_ATTACHED_TO_TOW_TRUCK(v, car) or Nb.IS_ENTITY_ATTACHED_TO_ENTITY(car, v)
end
local function unhook(v, car)
  if Nb.IS_VEHICLE_ATTACHED_TO_TOW_TRUCK(v, car) then N.DETACH_VEHICLE_FROM_TOW_TRUCK(v, car) end
  if Nb.IS_ENTITY_ATTACHED_TO_ENTITY(car, v) then N.DETACH_ENTITY(car, true, true) end
end
local function tow_update(v, px, py, speed)
  local car = job.car
  if not Nb.DOES_ENTITY_EXIST(car) then clear_job(true) return end
  if job.stage == "hook" then
    if hooked(v, car) then
      job.stage = "impound"
      set_target(IMPOUND[1], IMPOUND[2], IMPOUND[3], 5, "Impound lot")
      notify("Hooked. To the impound lot in Davis.")
      return
    end
    -- Help with the hook: the truck's back close to the car, stopped.
    local hx, hy = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(v, 0.0, -5.5, 0.0)
    local cx, cy = Nv.GET_ENTITY_COORDS(car, true)
    if dist2d(hx, hy, cx, cy) < 4.0 and speed < 2.0 then
      if job.hook_tried and game.time() - job.hook_tried > 500 then
        N.ATTACH_ENTITY_TO_ENTITY(car, v, 0, 0.0, -7.0, 0.4, 6.0, 0.0, 0.0, false, false, true, false, 2, true)
      elseif not job.hook_tried then
        N.ATTACH_VEHICLE_TO_TOW_TRUCK(v, car, false, 0.0, 0.0, 0.0)
        job.hook_tried = game.time()
      end
    end
  elseif job.stage == "impound" then
    if not hooked(v, car) then
      job.stage, job.hook_tried = "hook", nil
      local cx, cy, cz = Nv.GET_ENTITY_COORDS(car, true)
      set_target(cx, cy, cz, 5, "Broken-down car")
      notify("The car came off the hook")
      return
    end
    if dist2d(px, py, IMPOUND[1], IMPOUND[2]) < 25.0 and speed < 2.0 then
      unhook(v, car)
      stats.tows = (stats.tows or 0) + 1
      pay(180 + (game.time() - job.started < 240000 and 70 or 0), "Tow job")
      clear_job(true)
    end
  end
end

-- Firefighter: a car on fire; put it out before it spreads (3 minutes).
local function new_fire()
  local v = vehicle()
  if not v or not in_model(v, FIRE_TRUCKS) then stop_job("Firefighter: get in a fire truck (the menu has one)") return end
  local m = load_model("EMPEROR")
  if not m then job.next_at = game.time() + 3000 return end
  local x, y, z = road_away(250, 600)
  local car = N.CREATE_VEHICLE(m, x, y, z, 0.0, false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(m)
  N.SET_ENTITY_AS_MISSION_ENTITY(car, true, true)
  job.cars, job.fires = {car}, {}
  job.fire_at = {x, y, z}
  job.stage, job.lit, job.deadline = "fire", false, game.time() + 180000
  set_target(x, y, z, 1, "Fire")
  notify("Firefighter: a car is burning (red). 3 minutes.")
end
local function light_fire()
  local x, y, z = job.fire_at[1], job.fire_at[2], job.fire_at[3]
  N.START_ENTITY_FIRE(job.cars[1])
  for _, o in ipairs({{2.5, 0}, {-2.5, 0}, {0, 3}, {0, -3}}) do
    job.fires[#job.fires + 1] = N.START_SCRIPT_FIRE(x + o[1], y + o[2], z, 10, false)
  end
  job.lit = true
end
J.light_fire = light_fire
local function fire_update(v, px, py, speed)
  local x, y, z = job.fire_at[1], job.fire_at[2], job.fire_at[3]
  -- The fire is lit when you come near (fires far from the player go out by themselves).
  if not job.lit and dist2d(px, py, x, y) < 150.0 then light_fire() end
  if game.time() > job.deadline then notify("~r~Firefighter: it spread. Too late.~s~") clear_job(true) return end
  if job.lit and N.GET_NUMBER_OF_FIRES_IN_RANGE(x, y, z, 12.0) == 0
      and not (Nb.DOES_ENTITY_EXIST(job.cars[1]) and Nb.IS_ENTITY_ON_FIRE(job.cars[1])) then
    local left = (job.deadline - game.time()) / 1000
    stats.fires = (stats.fires or 0) + 1
    pay(220 + left, "Fire out")
    clear_job(true)
  end
end

-- Deliveries: three addresses, in a van; a bonus for the whole round in time.
local function new_delivery()
  local v = vehicle()
  local class = v and N.GET_VEHICLE_CLASS(v)
  if class ~= 12 and class ~= 20 then stop_job("Deliveries: get in a van (the menu has one)") return end
  job.drops, job.left = {}, 3
  for i = 1, 3 do job.drops[i] = {road_away(200 + i * 150, 500 + i * 200)} end
  job.stage, job.deadline = "drop", game.time() + 360000
  local d = job.drops[1]
  set_target(d[1], d[2], d[3], 2, "Delivery")
  notify("Deliveries: 3 parcels. Stop at each address (green). 6 minutes for the bonus.")
end
local function delivery_update(v, px, py, speed)
  local d = job.drops[4 - job.left]
  if dist2d(px, py, d[1], d[2]) < 10.0 and speed < 1.0 then
    job.hold = (job.hold or 0) + Nf.GET_FRAME_TIME()
    if job.hold < 2.0 then return end
    job.hold = 0
    job.left = job.left - 1
    pay(60, "Parcel delivered")
    if job.left == 0 then
      if game.time() < job.deadline then pay(120, "Round bonus") end
      stats.rounds = (stats.rounds or 0) + 1
      clear_job(true)
      return
    end
    local n = job.drops[4 - job.left]
    set_target(n[1], n[2], n[3], 2, "Delivery")
  else
    job.hold = 0
  end
end

-- Flight school: six rings in the air around where you took off, then land back there.
local function new_flight()
  local v = vehicle()
  if not v then stop_job("Flight school: get in a plane or helicopter (the menu has one)") return end
  local m = N.GET_ENTITY_MODEL(v)
  if not Nb.IS_THIS_MODEL_A_PLANE(m) and not Nb.IS_THIS_MODEL_A_HELI(m) then
    stop_job("Flight school: get in a plane or helicopter (the menu has one)")
    return
  end
  local x, y, z = Nv.GET_ENTITY_COORDS(v, true)
  local a0 = math.rad(Nf.GET_ENTITY_HEADING(v))
  job.rings, job.ring = {}, 1
  for i = 1, 6 do
    local a = a0 + i * math.pi / 3
    job.rings[i] = {x - math.sin(a) * 450, y + math.cos(a) * 450, z + 120 + (i % 3) * 60}
  end
  job.rings[7] = {x, y, z}
  job.stage, job.started = "ring", game.time()
  local r = job.rings[1]
  set_target(r[1], r[2], r[3], 5, "Ring 1")
  N.SET_BLIP_ROUTE(job.blip, false)
  notify("Flight school: fly through 6 rings (yellow), then land where you started")
end
local function flight_update(v, px, py, speed)
  local r = job.rings[job.ring]
  local x, y, z = Nv.GET_ENTITY_COORDS(v, true)
  if job.ring <= 6 then
    if not job.cp then
      job.cp = N.CREATE_CHECKPOINT(42, r[1], r[2], r[3], r[1], r[2], r[3], 25.0, 255, 200, 40, 140, 0)
    end
    if math.sqrt((x - r[1]) ^ 2 + (y - r[2]) ^ 2 + (z - r[3]) ^ 2) < 30.0 then
      N.DELETE_CHECKPOINT(job.cp) job.cp = nil
      N.PLAY_SOUND_FRONTEND(-1, "CHECKPOINT_NORMAL", "HUD_MINI_GAME_SOUNDSET", true)
      job.ring = job.ring + 1
      local n = job.rings[job.ring]
      set_target(n[1], n[2], n[3], 5, job.ring <= 6 and ("Ring " .. job.ring) or "Land here")
      N.SET_BLIP_ROUTE(job.blip, false)
    end
  elseif dist2d(x, y, r[1], r[2]) < 60.0 and not Nb.IS_ENTITY_IN_AIR(v) and speed < 2.0 then
    local secs = (game.time() - job.started) / 1000
    stats.flights = (stats.flights or 0) + 1
    pay(300 + math.max(0, 240 - secs) * 2, string.format("Flight school (%d s)", math.floor(secs)))
    stop_job()
  end
end

-- Train driver: a freight train from the nearest track; hold the throttle (accelerate / brake) and
-- stop at each station. Stations are measured along the line: the next one is 0.8-1.6 km on.
local TRAIN_MODELS = {"FREIGHT", "FREIGHTCAR", "FREIGHTCONT1", "FREIGHTCONT2", "FREIGHTGRAIN", "TANKERCAR"}
J.TRAIN_MODELS = TRAIN_MODELS
local function new_train()
  if job.train then
    job.station_at = job.travelled + 800 + math.random() * 800
    job.stage = "drive"
    return
  end
  for _, n in ipairs(TRAIN_MODELS) do if not load_model(n) then stop_job("Train driver: no trains in this game") return end end
  local x, y, z = Nv.GET_ENTITY_COORDS(me(), true)
  local train = N.CREATE_MISSION_TRAIN(0, x, y, z, true)
  for _, n in ipairs(TRAIN_MODELS) do N.SET_MODEL_AS_NO_LONGER_NEEDED(joaat(n)) end
  if train == 0 then stop_job("Train driver: no train") return end
  job.train, job.train_speed, job.travelled = train, 0.0, 0.0
  local tx, ty, tz = Nv.GET_ENTITY_COORDS(train, true)
  log(string.format("train at %.0f %.0f %.0f (asked near %.0f %.0f)", tx, ty, tz, x, y))
  N.SET_PED_INTO_VEHICLE(me(), train, -1)
  job.station_at = 800 + math.random() * 800
  job.stage = "drive"
  notify("Train driver: accelerate and brake to drive. Stop at the station.")
end
local function train_update(v, px, py, speed)
  local train = job.train
  if not train or not Nb.DOES_ENTITY_EXIST(train) then stop_job("Train driver: the train is gone") return end
  if v ~= train and not Nb.IS_PED_IN_VEHICLE(me(), train, false) then return end
  local dt = Nf.GET_FRAME_TIME()
  local throttle = Nf.GET_CONTROL_NORMAL(0, 71) - Nf.GET_CONTROL_NORMAL(0, 72)
  job.train_speed = math.max(0.0, math.min(28.0, job.train_speed + throttle * 3.0 * dt))
  N.SET_TRAIN_SPEED(train, job.train_speed)
  N.SET_TRAIN_CRUISE_SPEED(train, job.train_speed)
  job.travelled = job.travelled + job.train_speed * dt
  local to_go = job.station_at - job.travelled
  if to_go < -80 then
    notify("~o~You missed the station~s~")
    job.station_at = job.travelled + 800 + math.random() * 800
  elseif math.abs(to_go) < 40 and job.train_speed < 0.5 then
    stats.stations = (stats.stations or 0) + 1
    pay(120 + math.floor(40 - math.abs(to_go)) * 3, "Station stop")
    job.station_at = job.travelled + 800 + math.random() * 800
  end
end
J.train_update = train_update

local MORE = {
  tow = {new = new_tow, update = tow_update, name = "TOWING"},
  fire = {new = new_fire, update = fire_update, name = "FIREFIGHTER"},
  delivery = {new = new_delivery, update = delivery_update, name = "DELIVERIES"},
  flight = {new = new_flight, update = flight_update, name = "FLIGHT SCHOOL"},
  train = {new = new_train, update = train_update, name = "TRAIN"},
}
J.MORE = MORE

local function get_vehicle(names, where)
  local m
  for _, n in ipairs(names) do m = load_model(n) if m then break end end
  if not m then notify("Not in this game") return nil end
  local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 8.0, 0.0)
  if where ~= "here" then
    local rx, ry, rz = road_near(x, y, z)
    if dist2d(rx, ry, x, y) < 40.0 then x, y, z = rx, ry, rz end
  end
  local v = N.CREATE_VEHICLE(m, x, y, z + (where == "here" and 1.0 or 0.0), Nf.GET_ENTITY_HEADING(me()), false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(m)
  N.SET_PED_INTO_VEHICLE(me(), v, -1)
  N.SET_VEHICLE_AS_NO_LONGER_NEEDED(native.ref(v))
  return v
end
J.get_vehicle = get_vehicle
J.TOW_TRUCKS, J.FIRE_TRUCKS, J.DELIVERY_VANS = TOW_TRUCKS, FIRE_TRUCKS, DELIVERY_VANS

--- menu -------------------------------------------------------------------------------------------

local function start(kind)
  stop_job()
  job = {kind = kind, stage = "next", next_at = 0}
end
J.start = start

local function get_ambulance()
  local model = joaat("AMBULANCE")
  N.REQUEST_MODEL(model)
  local t0 = game.time()
  while not Nb.HAS_MODEL_LOADED(model) do
    if game.time() - t0 > 5000 then return nil end
    wait(0)
  end
  local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 6.0, 0.0)
  local rx, ry, rz = road_near(x, y, z)
  if dist2d(rx, ry, x, y) < 40.0 then x, y, z = rx, ry, rz end
  local v = N.CREATE_VEHICLE(model, x, y, z, Nf.GET_ENTITY_HEADING(me()), false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
  N.SET_PED_INTO_VEHICLE(me(), v, -1)
  N.SET_VEHICLE_AS_NO_LONGER_NEEDED(native.ref(v))
  return v
end
J.get_ambulance = get_ambulance

local main = Menu.new("Side Jobs", "JOBS")
main:Action("Taxi: start driving fares", function() start("taxi") end)
main:Action("Paramedic: start answering calls", function() start("medic") end)
main:Action("Paramedic: get an ambulance", function() get_ambulance() end)
main:Action("Towing: start", function() start("tow") end)
main:Action("Towing: get a tow truck", function() get_vehicle(TOW_TRUCKS) end)
main:Action("Firefighter: start", function() start("fire") end)
main:Action("Firefighter: get a fire truck", function() get_vehicle(FIRE_TRUCKS) end)
main:Action("Deliveries: start", function() start("delivery") end)
main:Action("Deliveries: get a van", function() get_vehicle(DELIVERY_VANS) end)
main:Action("Flight school: get a helicopter and start", function() if get_vehicle({"MAVERICK", "FROGGER"}, "here") then start("flight") end end)
main:Action("Flight school: start (in a plane or helicopter)", function() start("flight") end)
main:Action("Train driver: start", function() start("train") end)
main:Action("Stop the job", function() stop_job("Job stopped") end)
local career_menu = Menu.new("Career", "RANKS AND TOTALS")
local function rebuild_career()
  career_menu:Clear()
  for _, k in ipairs(KINDS) do
    local r, done = rank_of(k[1])
    local earned = career[k[1]] and career[k[1]].earned or 0
    local nxt
    for _, rk in ipairs(RANKS) do if rk[1] > done then nxt = rk break end end
    career_menu:Action(string.format("%-14s %-9s %3d done  $%d%s", k[2], r[2], done, earned,
      nxt and string.format("  (%d to %s)", nxt[1] - done, nxt[2]) or ""), nil)
  end
end
rebuild_career()
J.rebuild_career = rebuild_career
main:Submenu("Career", career_menu)
J.menus = {main = main, career = career_menu}

--- every frame ------------------------------------------------------------------------------------

local function hud()
  if not job then return end
  -- Rank and streak, above the job line.
  local r = rank_of(job.kind)
  ui.text(string.format("%s  x%.2f%s", r[2]:upper(), r[3] + streak_bonus(),
    shift.streak > 1 and string.format("   STREAK %d", shift.streak) or ""), 0.5, 0.885,
    {centre = true, scale = 0.34, outline = true, colour = {240, 200, 80, 255}})
  local text
  if MORE[job.kind] then
    text = MORE[job.kind].name .. (job.stage == "next" and "  waiting for the next call..." or "")
    if job.deadline and job.stage ~= "next" then text = text .. string.format("   %d s", math.max(0, math.floor((job.deadline - game.time()) / 1000))) end
    if job.kind == "train" and job.station_at then
      text = text .. string.format("   %.0f km/h   station in %d m", (job.train_speed or 0) * 3.6, math.floor(job.station_at - job.travelled))
    end
    if job.kind == "delivery" and job.left then text = text .. string.format("   %d parcels left", job.left) end
    if job.kind == "flight" and job.ring then text = text .. (job.ring <= 6 and string.format("   ring %d/6", job.ring) or "   land") end
    text = text .. string.format("   $%d", stats.earned)
  elseif job.kind == "taxi" then
    text = job.stage == "ride" and ("TAXI  to " .. job.place) or (job.stage == "next" and "TAXI  looking for a fare..." or "TAXI  pick up the passenger")
    text = text .. string.format("   fares %d  $%d", stats.fares, stats.earned)
  else
    local left = job.deadline and math.max(0, (job.deadline - game.time()) / 1000.0) or 0
    text = job.stage == "next" and "PARAMEDIC  waiting for a call..." or string.format("PARAMEDIC  %s   %d s",
      job.stage == "hospital" and ("to " .. job.place) or "reach the patient", math.floor(left))
  end
  ui.text(text, 0.5, 0.92, {centre = true, scale = 0.42, outline = true})
end

local function update()
  if not job then return end
  if Nb.IS_ENTITY_DEAD(me()) then stop_job("Job over") return end
  if job.stage == "next" then
    if game.time() >= job.next_at then
      if job.kind == "taxi" then new_fare() elseif job.kind == "medic" then new_patient() else MORE[job.kind].new() end
    end
    return
  end
  local v = vehicle()
  if not v then
    if job.stage ~= "pickup" or job.kind == "medic" then return end  -- out of the car: wait
    return
  end
  local px, py = Nv.GET_ENTITY_COORDS(me(), true)
  local speed = Nf.GET_ENTITY_SPEED(v)
  if job.kind == "taxi" then taxi_update(v, px, py, speed)
  elseif job.kind == "medic" then medic_update(v, px, py, speed)
  else MORE[job.kind].update(v, px, py, speed) end
end

function on_stop() clear_job(false) end

local was_open = false
function tick()
  -- (the career page shows the totals as they are when the menu opens)
  if Menu.IsOpen() and not was_open then rebuild_career() end
  was_open = Menu.IsOpen()
  local ok, err = pcall(update)
  if not ok then log("update failed: " .. tostring(err)) end
  hud()
  Menu.Update(config.menu_key, main)
end

log("Side Jobs loaded: " .. config.menu_key .. " opens the menu")
