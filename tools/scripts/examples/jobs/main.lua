-- Side Jobs: taxi fares and paramedic calls, an original example mod in the spirit of the popular
-- PC job scripts (ride-hailing driver, ambulance missions).
--
-- ` (the key left of 1) opens the menu: start or stop a job, get an ambulance. Change it in
-- `config` below; the menu is also in the controller's Mods menu.
--   Taxi       in any car with a free back seat. A passenger waits nearby (blue blip): stop next to
--              them, take them where they ask (yellow route), stop there. Fare by distance, and a
--              tip for a quick ride. The next fare comes by itself until you stop the job.
--   Paramedic  in an ambulance. Someone is hurt somewhere near (red blip and a timer): get there,
--              stop, they are loaded in, then drive to the nearest hospital before the timer runs
--              out. Pay by distance, plus a bonus for time left.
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
local function pay(amount, why)
  amount = math.floor(amount + 0.5)
  local stat = cash_stat()
  if stat then
    local r = native.ref()
    N.STAT_GET_INT(stat, r, -1)
    N.STAT_SET_INT(stat, r:int() + amount, true)
  end
  stats.earned = stats.earned + amount
  notify(string.format("%s: ~g~$%d~s~", why, amount))
  N.PLAY_SOUND_FRONTEND(-1, "PICK_UP", "HUD_FRONTEND_DEFAULT_SOUNDSET", true)
  return amount
end
J.cash_stat = cash_stat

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
  if job.blip then N.REMOVE_BLIP(native.ref(job.blip)) end
  if job.ped and Nb.DOES_ENTITY_EXIST(job.ped) then
    N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(job.ped, false)
    N.SET_PED_AS_NO_LONGER_NEEDED(native.ref(job.ped))
  end
  local kind = job.kind
  job = nil
  if keep_kind then job = {kind = kind, stage = "next", next_at = game.time() + 5000} end
end
local function stop_job(why)
  if job and why then notify(why) end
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
main:Action("Stop the job", function() stop_job("Job stopped") end)
J.menus = {main = main}

--- every frame ------------------------------------------------------------------------------------

local function hud()
  if not job then return end
  local text
  if job.kind == "taxi" then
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
      if job.kind == "taxi" then new_fare() else new_patient() end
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
  if job.kind == "taxi" then taxi_update(v, px, py, speed) else medic_update(v, px, py, speed) end
end

function on_stop() clear_job(false) end

function tick()
  local ok, err = pcall(update)
  if not ok then log("update failed: " .. tostring(err)) end
  hud()
  Menu.Update(config.menu_key, main)
end

log("Side Jobs loaded: " .. config.menu_key .. " opens the menu")
