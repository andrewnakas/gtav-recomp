-- Beat Patrol: play as a police officer (go on duty, answer calls, traffic stops, pursuits,
-- arrests). An original mod, written from a behavioural spec of the police-duty genre.
--
-- F12 opens the patrol menu (every action is in it, for mouse and touch). Keys:
--   Y          accept a call / interact (talk to a stopped driver, cuff, put in car)
--   U          decline a call
--   T          start a traffic stop on the car ahead (then siren or T again to signal it)
--   End        end the current call / stop / pursuit
--   aim + Y    (hold) make a suspect surrender

local S = require("shvdn")
local Menu = require("menu")
local P = require("patrol_state")

local config = {
  keys = {menu = "F12", accept = "Y", decline = "U", interact = "Y", stop = "T", ["end"] = "End"},
  duty_anywhere = true,                 -- the menu can start duty anywhere (stations always work)
  officer_model = "s_m_y_cop_01",
  patrol_car = "POLICE",
  call_interval = {90, 240},            -- seconds between calls while available
  first_call = {45, 90},
  offer_window = 12,                    -- seconds to accept
  escape_time = 75,                     -- seconds without visual contact before a suspect escapes
  visual_range = {vehicle = 150.0, foot = 60.0},
  max_units = 3,
}

local stations = {
  {"Mission Row", 432.0, -981.0, 30.7}, {"Vespucci", -1108.0, -845.0, 19.3}, {"Davis", 360.0, -1584.0, 29.3},
  {"La Mesa", 826.0, -1290.0, 28.2}, {"Vinewood", 639.0, 1.0, 82.8}, {"Rockford Hills", -561.0, -132.0, 38.0},
  {"Sandy Shores", 1855.0, 3683.0, 34.3}, {"Paleto Bay", -446.0, 6014.0, 31.7},
}

--- helpers -----------------------------------------------------------------------------------

local function me() return N.PLAYER_PED_ID() end
local function pl() return N.PLAYER_ID() end
local function pos(e) return S.Vector3.new(Nv.GET_ENTITY_COORDS(e, true)) end
local function dist(a, b) return a:DistanceTo(b) end
local function alive(e) return e and e ~= 0 and Nb.DOES_ENTITY_EXIST(e) and not Nb.IS_ENTITY_DEAD(e) end
local function exists(e) return e and e ~= 0 and Nb.DOES_ENTITY_EXIST(e) end
local function rnd(a, b) return a + math.random() * (b - a) end
local function chance(p) return math.random() < p end
local function now() return game.time() end

local queue, last_note = {}, 0
local function note(text) queue[#queue + 1] = text end   -- at most one notification a second
local function flush_notes()
  if #queue > 0 and now() - last_note > 1000 then
    S.UI.Notify(table.remove(queue, 1))
    last_note = now()
  end
end
local function say(text, ms) S.UI.ShowSubtitle(text, ms or 3000) end
local function help(text) S.UI.ShowHelpMessage(text, 1, false) end

local function load_model(name)
  local h = type(name) == "string" and joaat(name) or name
  if not Nb.IS_MODEL_IN_CDIMAGE(h) then return nil end
  N.REQUEST_MODEL(h)
  local t0 = now()
  while not Nb.HAS_MODEL_LOADED(h) do
    if now() - t0 > 5000 then return nil end
    wait(0)
  end
  return h
end

local function blip_entity(e, colour, name)
  local b = N.ADD_BLIP_FOR_ENTITY(e)
  N.SET_BLIP_COLOUR(b, colour)
  if name then S.Blip.wrap(b).Name = name end
  return b
end
local function remove_blip(b)
  if b and b ~= 0 and Nb.DOES_BLIP_EXIST(b) then
    local r = native.ref(b)
    N.REMOVE_BLIP(r)
  end
end
local function release_ped(p)
  if exists(p) then local r = native.ref(p) N.SET_PED_AS_NO_LONGER_NEEDED(r) end
end
local function release_vehicle(v)
  if exists(v) then local r = native.ref(v) N.SET_VEHICLE_AS_NO_LONGER_NEEDED(r) end
end
local function delete_ped(p)
  if exists(p) then
    N.SET_ENTITY_AS_MISSION_ENTITY(p, true, true)
    local r = native.ref(p)
    N.DELETE_PED(r)
  end
end

-- A road point near pos, at least min_d away (for spawning out of view).
local function road_point(near, min_d, max_d)
  local out, heading = native.ref(), native.ref()
  for _ = 1, 12 do
    local a, d = rnd(0, 2 * math.pi), rnd(min_d, max_d)
    local x, y = near.X + math.cos(a) * d, near.Y + math.sin(a) * d
    if Nb.GET_CLOSEST_VEHICLE_NODE_WITH_HEADING(x, y, near.Z, out, heading, 1, 3.0, 0) then
      local p = S.Vector3.new(out:vec())
      if dist(p, near) >= min_d * 0.7 then return p, heading:float() end
    end
  end
  return nil
end

local first_names = {"James", "Maria", "Robert", "Linda", "Carlos", "Aisha", "Kevin", "Mei", "Darnell", "Sofia",
  "Tyler", "Grace", "Luis", "Hannah", "Andre", "Olivia", "Victor", "Nina", "Dwayne", "Rosa"}
local last_names = {"Walker", "Ramirez", "Chen", "Johnson", "Okafor", "Novak", "Fischer", "Patel", "Brooks",
  "Morales", "Kim", "Sullivan", "Reyes", "Hart", "Ivanov", "Price", "Delgado", "Murphy", "Lopez", "Grant"}

-- Hidden traits and a generated identity, remembered per ped.
local people = {}
local function person(p)
  local id = people[p]
  if id then return id end
  local wanted = chance(0.12) and (chance(0.4) and "felony warrant" or "minor warrant") or nil
  id = {
    name = first_names[math.random(#first_names)] .. " " .. last_names[math.random(#last_names)],
    age = math.random(18, 70),
    licence = ({"valid", "valid", "valid", "valid", "expired", "suspended", "none"})[math.random(7)],
    wanted = wanted,
    armed = chance(wanted and 0.35 or 0.06),
    compliance = wanted and rnd(0.2, 0.7) or rnd(0.6, 1.0),
    drunk = chance(0.1),
    carrying = chance(0.15) and (chance(0.5) and "narcotics" or "an open container") or nil,
  }
  people[p] = id
  return id
end
local plates = {}
local function plate_record(v)
  local r = plates[v]
  if r then return r end
  r = {owner = first_names[math.random(#first_names)] .. " " .. last_names[math.random(#last_names)],
       stolen = Nb.IS_VEHICLE_STOLEN(v) or chance(0.05), insured = chance(0.85)}
  plates[v] = r
  return r
end

--- duty ------------------------------------------------------------------------------------

local cop_group = joaat("COP")
local duty = {old_model = 0, car = 0, car_blip = 0, station_blips = {}}

local function spawn_patrol_car()
  local h = load_model(config.patrol_car)
  if not h then return note("No patrol car available") end
  local p, heading = road_point(pos(me()), 8.0, 40.0)
  p = p or pos(me()) + S.Vector3.new(4.0, 0.0, 0.0)
  duty.car = N.CREATE_VEHICLE(h, p.X, p.Y, p.Z, heading or 0.0, false, false)
  N.SET_VEHICLE_ON_GROUND_PROPERLY(duty.car)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(h)
  duty.car_blip = blip_entity(duty.car, 3, "Patrol car")
end

local function next_call_time(range) P.next_call = now() + rnd(range[1], range[2]) * 1000 end

function P.api.go_on_duty()
  if P.on_duty then return end
  N.DO_SCREEN_FADE_OUT(500)
  wait(600)
  duty.old_model = N.GET_ENTITY_MODEL(me())
  local h = load_model(config.officer_model)
  if h then
    N.SET_PLAYER_MODEL(pl(), h)
    N.SET_PED_DEFAULT_COMPONENT_VARIATION(me())
    N.SET_MODEL_AS_NO_LONGER_NEEDED(h)
  end
  local p = me()
  N.SET_PED_RELATIONSHIP_GROUP_HASH(p, cop_group)
  N.SET_MAX_WANTED_LEVEL(0)
  N.CLEAR_PLAYER_WANTED_LEVEL(pl())
  N.SET_DISPATCH_COPS_FOR_PLAYER(pl(), false)
  for _, w in ipairs({"WEAPON_PISTOL", "WEAPON_STUNGUN", "WEAPON_NIGHTSTICK", "WEAPON_FLASHLIGHT", "WEAPON_PUMPSHOTGUN"}) do
    N.GIVE_DELAYED_WEAPON_TO_PED(p, joaat(w), 250, false)
  end
  N.SET_PED_ARMOUR(p, 100)
  spawn_patrol_car()
  N.DO_SCREEN_FADE_IN(500)
  P.on_duty, P.available = true, true
  next_call_time(config.first_call)
  note("~b~On duty.~s~ Stay available for calls. F12: patrol menu")
end

local function end_everything(reason) end  -- (defined below)

function P.api.go_off_duty()
  if not P.on_duty then return end
  end_everything("off duty")
  N.DO_SCREEN_FADE_OUT(500)
  wait(600)
  local h = load_model(duty.old_model ~= 0 and duty.old_model or "player_zero")
  if h then
    N.SET_PLAYER_MODEL(pl(), h)
    N.SET_PED_DEFAULT_COMPONENT_VARIATION(me())
    N.SET_MODEL_AS_NO_LONGER_NEEDED(h)
  end
  N.SET_MAX_WANTED_LEVEL(5)
  N.SET_DISPATCH_COPS_FOR_PLAYER(pl(), true)
  remove_blip(duty.car_blip)
  release_vehicle(duty.car)
  duty.car = 0
  N.DO_SCREEN_FADE_IN(500)
  P.on_duty = false
  local s = P.stats
  note(string.format("~b~Off duty.~s~ Arrests %d, tickets %d, calls %d, pursuits %d won / %d lost",
                     s.arrests, s.tickets, s.calls, s.pursuits_won, s.pursuits_lost))
end

local function near_station(range)
  local p = pos(me())
  for _, s in ipairs(stations) do
    if dist(p, S.Vector3.new(s[2], s[3], s[4])) < range then return s end
  end
end

--- pursuits ---------------------------------------------------------------------------------

local function suspect_add(list, ped, veh)
  list[#list + 1] = {ped = ped, veh = veh, blip = blip_entity(ped, 1, "Suspect"), last_seen = now(), state = "fleeing"}
end

local function flee(s)
  local p = s.ped
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(p, true)
  N.SET_PED_KEEP_TASK(p, true)
  if Nb.IS_PED_IN_ANY_VEHICLE(p, false) then
    local v = N.GET_VEHICLE_PED_IS_IN(p, false)
    if N.GET_PED_IN_VEHICLE_SEAT(v, -1) == p then
      N.TASK_SMART_FLEE_PED(p, me(), 2000.0, -1, false, false)
      N.SET_DRIVE_TASK_DRIVING_STYLE(p, 786468)
      N.SET_DRIVER_ABILITY(p, rnd(0.5, 1.0))
      N.SET_DRIVER_AGGRESSIVENESS(p, rnd(0.5, 1.0))
      return
    end
  end
  if person(p).armed and chance(0.5) then
    N.GIVE_DELAYED_WEAPON_TO_PED(p, joaat("WEAPON_PISTOL"), 60, true)
    N.TASK_COMBAT_PED(p, me(), 0, 16)
  else
    N.TASK_SMART_FLEE_PED(p, me(), 500.0, -1, false, false)
  end
end

function P.api.start_pursuit(peds)
  if P.pursuit then
    for _, p in ipairs(peds) do suspect_add(P.pursuit.suspects, p) flee(P.pursuit.suspects[#P.pursuit.suspects]) end
    return
  end
  P.pursuit = {suspects = {}, started = now()}
  for _, p in ipairs(peds) do
    suspect_add(P.pursuit.suspects, p)
    flee(P.pursuit.suspects[#P.pursuit.suspects])
  end
  note("~r~Pursuit in progress.~s~ F12 to call for backup")
  N.PLAY_SOUND_FRONTEND(-1, "TIMER_STOP", "HUD_MINI_GAME_SOUNDSET", true)
end

local function end_pursuit(won)
  local pu = P.pursuit
  if not pu then return end
  for _, s in ipairs(pu.suspects) do remove_blip(s.blip) end
  for _, u in ipairs(P.units) do
    if alive(u.ped) and exists(u.veh) then N.TASK_VEHICLE_DRIVE_WANDER(u.ped, u.veh, 15.0, 786603) end
  end
  if won then P.stats.pursuits_won = P.stats.pursuits_won + 1 note("~g~Pursuit over.~s~")
  else P.stats.pursuits_lost = P.stats.pursuits_lost + 1 note("~o~Suspect lost.~s~ Pursuit called off") end
  P.pursuit = nil
end

local function surrender(s)
  local p = s.ped
  if Nb.IS_PED_IN_ANY_VEHICLE(p, false) then N.TASK_LEAVE_VEHICLE(p, N.GET_VEHICLE_PED_IS_IN(p, false), 256) wait(1500) end
  N.CLEAR_PED_TASKS(p)
  N.SET_PED_RELATIONSHIP_GROUP_HASH(p, joaat("CIVMALE"))
  N.REMOVE_ALL_PED_WEAPONS(p, true)
  N.TASK_HANDS_UP(p, -1, me(), -1, false)
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(p, true)
  s.state = "surrendered"
  note("Suspect is surrendering. Get close and press ~b~Y~s~ to cuff")
end
P.api.surrender_ped = function(p)
  if P.pursuit then
    for _, s in ipairs(P.pursuit.suspects) do if s.ped == p then return surrender(s) end end
  end
  surrender({ped = p})
end

local function update_pursuit()
  local pu = P.pursuit
  if not pu then return end
  local me_p, active = pos(me()), 0
  for _, s in ipairs(pu.suspects) do
    if s.state ~= "done" then
      local p = s.ped
      if not exists(p) or Nb.IS_ENTITY_DEAD(p) then
        s.state = "done" remove_blip(s.blip)
      elseif s.state == "cuffed" then
        s.state = "done" remove_blip(s.blip)
      else
        active = active + 1
        local in_veh = Nb.IS_PED_IN_ANY_VEHICLE(p, false)
        local range = in_veh and config.visual_range.vehicle or config.visual_range.foot
        local seen = dist(pos(p), me_p) < range
        for _, u in ipairs(P.units) do
          if not seen and alive(u.ped) and dist(pos(u.ped), pos(p)) < range then seen = true end
        end
        if seen then
          if now() - s.last_seen > 3000 then N.SET_BLIP_FLASHES(s.blip, false) end
          s.last_seen = now()
        else
          N.SET_BLIP_FLASHES(s.blip, true)
          if now() - s.last_seen > config.escape_time * 1000 then
            s.state = "done" remove_blip(s.blip) release_ped(p)
            note("A suspect got away")
            s.escaped = true
          end
        end
        -- A wrecked or stopped car: bail out on foot.
        if in_veh and s.state == "fleeing" then
          local v = N.GET_VEHICLE_PED_IS_IN(p, false)
          if Nf.GET_VEHICLE_ENGINE_HEALTH(v) < 300.0 or (Nb.IS_VEHICLE_STOPPED(v) and now() - pu.started > 8000) then
            s.stopped_since = s.stopped_since or now()
            if now() - s.stopped_since > 3000 then
              N.TASK_LEAVE_VEHICLE(p, v, 4160)
              s.stopped_since = nil
              wait(0)
              flee(s)
            end
          else
            s.stopped_since = nil
          end
        end
        -- Surrender: stunned, badly hurt, or held at gunpoint up close (checked every 2 s).
        if s.state == "fleeing" and now() - (s.checked or 0) > 2000 then
          s.checked = now()
          local id = person(p)
          local gunpoint = Nb.IS_PLAYER_FREE_AIMING_AT_ENTITY(pl(), p) and dist(pos(p), me_p) < 15.0
          if Nb.IS_PED_BEING_STUNNED(p, 0) or (N.GET_ENTITY_HEALTH(p) < 140 and chance(0.6))
             or (gunpoint and not in_veh and chance(id.compliance)) then
            surrender(s)
          end
        end
      end
    end
  end
  if active == 0 then
    local escaped = false
    for _, s in ipairs(pu.suspects) do escaped = escaped or s.escaped end
    end_pursuit(not escaped)
  end
end

--- backup ----------------------------------------------------------------------------------

function P.api.request_backup()
  if #P.units >= config.max_units then return note("All available units are already assigned") end
  local target = P.pursuit and P.pursuit.suspects[1] and P.pursuit.suspects[1].ped or me()
  local p, heading = road_point(pos(me()), 120.0, 220.0)
  if not p then return note("No unit could be routed") end
  local car, cop = load_model("POLICE"), load_model("s_m_y_cop_01")
  if not car or not cop then return end
  local v = N.CREATE_VEHICLE(car, p.X, p.Y, p.Z, heading or 0.0, false, false)
  local driver = N.CREATE_PED_INSIDE_VEHICLE(v, 6, cop, -1, false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(car)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(cop)
  N.SET_PED_AS_COP(driver, true)
  N.SET_PED_RELATIONSHIP_GROUP_HASH(driver, cop_group)
  N.GIVE_DELAYED_WEAPON_TO_PED(driver, joaat("WEAPON_PISTOL"), 100, false)
  N.SET_VEHICLE_SIREN(v, true)
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(driver, true)
  if target ~= me() and alive(target) then
    N.TASK_VEHICLE_CHASE(driver, target)
  else
    local t = pos(me())
    N.TASK_VEHICLE_DRIVE_TO_COORD(driver, v, t.X, t.Y, t.Z, 25.0, 1, car, 786468, 10.0, 1.0)
  end
  local u = {ped = driver, veh = v, blip = blip_entity(v, 3, "Backup"), since = now()}
  P.units[#P.units + 1] = u
  note("~b~Backup~s~ is on the way")
end

function P.api.dismiss_backup()
  for _, u in ipairs(P.units) do
    remove_blip(u.blip)
    if alive(u.ped) and exists(u.veh) then
      N.SET_VEHICLE_SIREN(u.veh, false)
      N.TASK_VEHICLE_DRIVE_WANDER(u.ped, u.veh, 15.0, 786603)
    end
    release_ped(u.ped) release_vehicle(u.veh)
  end
  P.units = {}
end

--- arrests ---------------------------------------------------------------------------------

local function cuff(p)
  N.CLEAR_PED_TASKS(p)
  N.SET_ENABLE_HANDCUFFS(p, true)
  N.REMOVE_ALL_PED_WEAPONS(p, true)
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(p, true)
  N.SET_PED_KEEP_TASK(p, true)
  N.TASK_FOLLOW_TO_OFFSET_OF_ENTITY(p, me(), 0.6, -1.0, 0.0, 1.5, -1, 0.5, true)
  P.prisoners[#P.prisoners + 1] = {ped = p, state = "following", blip = 0}
  if P.pursuit then for _, s in ipairs(P.pursuit.suspects) do if s.ped == p then s.state = "cuffed" end end end
  local id = person(p)
  note("Cuffed ~b~" .. id.name .. "~s~. Walk them to your car and press ~b~Y~s~ by a rear door")
end
P.api.cuff = cuff

local function seat_prisoner(pr, v)
  for _, seat in ipairs({1, 2}) do
    if Nb.IS_VEHICLE_SEAT_FREE(v, seat) then
      N.TASK_ENTER_VEHICLE(pr.ped, v, 10000, seat, 1.0, 1, 0)
      pr.state, pr.car = "in car", v
      local st = stations[1]
      local best = 1e9
      for _, s in ipairs(stations) do
        local d = dist(pos(me()), S.Vector3.new(s[2], s[3], s[4]))
        if d < best then best, st = d, s end
      end
      pr.station = st
      pr.blip = N.ADD_BLIP_FOR_COORD(st[2], st[3], st[4])
      N.SET_BLIP_ROUTE(pr.blip, true)
      S.Blip.wrap(pr.blip).Name = "Booking"
      note("Take the suspect to ~b~" .. st[1] .. "~s~ station for booking")
      return true
    end
  end
  note("No free rear seat")
end
P.api.seat_prisoner = seat_prisoner

local function update_prisoners()
  for i = #P.prisoners, 1, -1 do
    local pr = P.prisoners[i]
    if not alive(pr.ped) then
      remove_blip(pr.blip)
      table.remove(P.prisoners, i)
    elseif pr.state == "in car" and pr.station then
      local st = S.Vector3.new(pr.station[2], pr.station[3], pr.station[4])
      if dist(pos(me()), st) < 25.0 and Nb.IS_PED_IN_ANY_VEHICLE(pr.ped, false) then
        N.DO_SCREEN_FADE_OUT(400) wait(500)
        local id = person(pr.ped)
        delete_ped(pr.ped)
        remove_blip(pr.blip)
        N.DO_SCREEN_FADE_IN(400)
        P.stats.arrests = P.stats.arrests + 1
        local charges = id.wanted or (id.carrying and ("possession of " .. id.carrying)) or "obstruction"
        note("~g~Booked~s~ " .. id.name .. ": " .. charges)
        table.remove(P.prisoners, i)
      end
    end
  end
end

--- stops (traffic and on foot) ----------------------------------------------------------------

local function vehicle_ahead()
  local p = me()
  if not Nb.IS_PED_IN_ANY_VEHICLE(p, false) then return 0 end
  local mine = N.GET_VEHICLE_PED_IS_IN(p, false)
  for _, d in ipairs({10.0, 16.0, 22.0}) do
    local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(mine, 0.0, d, 0.0)
    local v = N.GET_CLOSEST_VEHICLE(x, y, z, 6.0, 0, 70)
    if v ~= 0 and v ~= mine then
      local driver = N.GET_PED_IN_VEHICLE_SEAT(v, -1)
      if driver ~= 0 and not Nb.IS_PED_A_PLAYER(driver) and N.GET_PED_TYPE(driver) ~= 6 then return v, driver end
    end
  end
  return 0
end

function P.api.start_traffic_stop(v, driver)
  if P.stop then return end
  if not v then v, driver = vehicle_ahead() end
  if not v or v == 0 then return note("No vehicle ahead to stop") end
  P.stop = {kind = "traffic", veh = v, ped = driver, state = "selected", blip = blip_entity(v, 5, "Stopped vehicle"),
            since = now()}
  person(driver)
  note("Vehicle selected. Turn on the siren (or press ~b~T~s~) to pull it over")
end

local function signal_stop()
  local st = P.stop
  local id = person(st.ped)
  if id.compliance < 0.45 and chance(0.7) then
    local v, p = st.veh, st.ped
    remove_blip(st.blip)
    P.stop = nil
    P.api.start_pursuit({p})
    return
  end
  -- Comply: slow down and stop by the roadside ahead.
  local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(st.veh, 3.0, 30.0, 0.0)
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(st.ped, true)
  N.TASK_VEHICLE_DRIVE_TO_COORD(st.ped, st.veh, x, y, z, 8.0, 1, N.GET_ENTITY_MODEL(st.veh), 786603, 4.0, 1.0)
  st.state = "pulling over"
  st.since = now()
end

local function update_stop()
  local st = P.stop
  if not st then return end
  if not alive(st.ped) then
    remove_blip(st.blip) P.stop = nil return
  end
  if st.kind == "traffic" then
    if st.state == "selected" then
      local mine = N.GET_VEHICLE_PED_IS_IN(me(), false)
      if (mine ~= 0 and Nb.IS_VEHICLE_SIREN_ON(mine)) or key.pressed(config.keys.stop) then signal_stop() end
      if now() - st.since > 30000 then remove_blip(st.blip) P.stop = nil end
    elseif st.state == "pulling over" then
      if Nb.IS_VEHICLE_STOPPED(st.veh) and now() - st.since > 2500 then
        N.SET_VEHICLE_ENGINE_ON(st.veh, false, false, true)
        N.TASK_STAND_STILL(st.ped, -1)
        st.state = "stopped"
        note("Vehicle stopped. Walk up to the driver's window and press ~b~Y~s~")
      elseif now() - st.since > 20000 then
        signal_stop()
      end
    end
  end
  if dist(pos(me()), pos(st.ped)) > 150.0 then
    remove_blip(st.blip)
    N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(st.ped, false)
    P.stop = nil
    note("Stop abandoned")
  end
end

local function end_stop(release)
  local st = P.stop
  if not st then return end
  remove_blip(st.blip)
  if release and alive(st.ped) then
    N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(st.ped, false)
    if st.kind == "traffic" and exists(st.veh) then
      if not Nb.IS_PED_IN_VEHICLE(st.ped, st.veh, false) then
        N.TASK_ENTER_VEHICLE(st.ped, st.veh, 10000, -1, 1.0, 1, 0)
        wait(4000)
      end
      N.SET_VEHICLE_ENGINE_ON(st.veh, true, false, true)
      N.TASK_VEHICLE_DRIVE_WANDER(st.ped, st.veh, 15.0, 786603)
    else
      N.TASK_WANDER_STANDARD(st.ped, 10.0, 10)
    end
    release_ped(st.ped)
    release_vehicle(st.veh)
  end
  P.stop = nil
end

-- The menu for a stopped driver or pedestrian.
local function interaction_menu()
  local st = P.stop
  local m = Menu.new("Stop", "INTERACTION")
  local id = person(st.ped)
  m:Action("Ask questions", function()
    if id.drunk then say("Driver: \"Wha- officer? I only had... two. Three.\"")
    elseif id.wanted then say("Subject: \"Why are you bothering me? I didn't do anything.\"")
    else say(({"\"Is there a problem, officer?\"", "\"I'm running late, sorry.\"", "\"Was I speeding?\""})[math.random(3)]) end
  end)
  m:Action("Request ID", function()
    note(string.format("~b~%s~s~, %d. Licence: %s. %s", id.name, id.age, id.licence,
                       id.wanted and ("~r~" .. id.wanted) or "No warrants"))
  end)
  if st.kind == "traffic" then
    m:Action("Run plate", function()
      local r = plate_record(st.veh)
      note(string.format("Plate ~b~%s~s~: owner %s, %s%s", Ns.GET_VEHICLE_NUMBER_PLATE_TEXT(st.veh), r.owner,
                         r.insured and "insured" or "~o~uninsured~s~", r.stolen and ", ~r~reported stolen" or ""))
    end)
    m:Action("Ask to step out", function()
      N.TASK_LEAVE_VEHICLE(st.ped, st.veh, 0)
      wait(2500)
      if id.compliance < 0.35 and chance(0.5) then
        Menu.Close() remove_blip(st.blip) P.stop = nil
        return P.api.start_pursuit({st.ped})
      end
      N.TASK_STAND_STILL(st.ped, -1)
    end)
  end
  m:Action("Frisk", function()
    if Nb.IS_PED_IN_ANY_VEHICLE(st.ped, false) then return note("Ask them to step out first") end
    note(id.armed and "Frisk: ~r~a concealed handgun" or id.carrying and ("Frisk: ~o~" .. id.carrying) or "Frisk: nothing")
  end)
  m:Action("Issue ticket", function()
    P.stats.tickets = P.stats.tickets + 1
    note("Ticket issued to " .. id.name)
    if id.compliance < 0.3 and chance(0.4) then
      Menu.Close() remove_blip(st.blip) P.stop = nil
      return P.api.start_pursuit({st.ped})
    end
  end)
  m:Action("Arrest", function()
    Menu.Close()
    local p = st.ped
    remove_blip(st.blip)
    P.stop = nil
    if Nb.IS_PED_IN_ANY_VEHICLE(p, false) then N.TASK_LEAVE_VEHICLE(p, N.GET_VEHICLE_PED_IS_IN(p, false), 0) wait(2500) end
    if id.compliance < 0.3 and chance(0.5) then return P.api.start_pursuit({p}) end
    cuff(p)
  end)
  m:Action("Release", function() Menu.Close() end_stop(true) note("Sent on their way") end)
  return m
end

-- Hold Y near a pedestrian (on foot) to stop them.
local function stop_pedestrian(p)
  N.CLEAR_PED_TASKS(p)
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(p, true)
  N.TASK_TURN_PED_TO_FACE_ENTITY(p, me(), -1)
  P.stop = {kind = "foot", ped = p, state = "stopped", blip = blip_entity(p, 5, "Stopped"), since = now()}
  local id = person(p)
  if id.compliance < 0.3 and chance(0.5) then
    remove_blip(P.stop.blip) P.stop = nil
    return P.api.start_pursuit({p})
  end
  note("Pedestrian stopped. Press ~b~Y~s~ to talk")
end

--- calls -------------------------------------------------------------------------------------

local calls = {}

local function clear_call(reason)
  local c = P.call
  if not c then return end
  remove_blip(c.area)
  if c.on_end then pcall(c.on_end, c, reason) end
  for _, e in ipairs(c.peds or {}) do if exists(e) and not (P.pursuit or P.stop) then release_ped(e) end end
  for _, e in ipairs(c.vehs or {}) do release_vehicle(e) end
  P.call = nil
  P.stats.calls = P.stats.calls + 1
  note("~g~Call cleared~s~ (" .. reason .. ")")
  next_call_time(config.call_interval)
end
end_everything = function(reason)
  if P.pursuit then end_pursuit(false) end
  if P.stop then end_stop(true) end
  if P.call then clear_call(reason) end
  P.api.dismiss_backup()
end

-- Common scene helpers.
local function spawn_car_with_driver(at, heading, car_model, ped_model)
  local h = load_model(car_model)
  local ph = load_model(ped_model or "a_m_y_downtown_01")
  if not h or not ph then return nil end
  local v = N.CREATE_VEHICLE(h, at.X, at.Y, at.Z, heading or 0.0, false, false)
  local d = N.CREATE_PED_INSIDE_VEHICLE(v, 4, ph, -1, false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(h)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(ph)
  return v, d
end

calls.stolen = {
  name = "Stolen vehicle", weight = 3,
  setup = function(c)
    c.where = road_point(pos(me()), 300.0, 900.0)
    return c.where ~= nil
  end,
  approach = function(c)
    local v, d = spawn_car_with_driver(c.where, 0.0, ({"SULTAN", "FUGITIVE", "BUFFALO", "PRIMO"})[math.random(4)])
    if not v then return false end
    N.SET_VEHICLE_IS_STOLEN(v, true)
    plates[v] = {owner = "reported by " .. last_names[math.random(#last_names)], stolen = true, insured = true}
    people[d] = nil
    person(d).compliance = rnd(0.1, 0.6)
    N.TASK_VEHICLE_DRIVE_WANDER(d, v, 18.0, 786603)
    c.peds, c.vehs = {d}, {v}
    c.suspect_blip = blip_entity(v, 1, "Stolen vehicle")
    note("Stolen car spotted: plate ~b~" .. Ns.GET_VEHICLE_NUMBER_PLATE_TEXT(v) .. "~s~. Pull it over")
    return true
  end,
  tick = function(c)
    local d = c.peds and c.peds[1]
    if d and (not alive(d) or (P.stop == nil and P.pursuit == nil and c.engaged and not Nb.IS_PED_IN_ANY_VEHICLE(d, false))) then
      return "handled"
    end
    if P.pursuit or P.stop then c.engaged = true remove_blip(c.suspect_blip) end
    if c.engaged and not P.pursuit and not P.stop then return "handled" end
  end,
  on_end = function(c) remove_blip(c.suspect_blip) end,
}

calls.pursuit = {
  name = "Pursuit in progress", weight = 2,
  setup = function(c)
    c.where = road_point(pos(me()), 250.0, 600.0)
    return c.where ~= nil
  end,
  approach = function(c)
    local v, d = spawn_car_with_driver(c.where, 0.0, ({"DOMINATOR", "GAUNTLET", "FELON", "SCHAFTER2"})[math.random(4)],
                                       "g_m_y_mexgoon_01")
    if not v then return false end
    person(d).compliance = 0.2
    person(d).wanted = "felony warrant"
    c.peds, c.vehs = {d}, {v}
    P.api.start_pursuit({d})
    return true
  end,
  tick = function(c) if c.peds and not P.pursuit then return "suspect dealt with" end end,
}

calls.assault = {
  name = "Assault in progress", weight = 3,
  setup = function(c)
    local p = road_point(pos(me()), 250.0, 700.0)
    if not p then return false end
    local safe = native.ref()
    if Nb.GET_SAFE_COORD_FOR_PED(p.X, p.Y, p.Z, true, safe, 16) then p = S.Vector3.new(safe:vec()) end
    c.where = p
    return true
  end,
  approach = function(c)
    local a, b = load_model("a_m_y_methhead_01"), load_model("a_m_m_skater_01")
    if not a or not b then return false end
    local p1 = N.CREATE_PED(4, a, c.where.X, c.where.Y, c.where.Z, 0.0, false, false)
    local p2 = N.CREATE_PED(4, b, c.where.X + 1.5, c.where.Y, c.where.Z, 180.0, false, false)
    N.SET_MODEL_AS_NO_LONGER_NEEDED(a) N.SET_MODEL_AS_NO_LONGER_NEEDED(b)
    N.TASK_COMBAT_PED(p1, p2, 0, 16)
    person(p1).compliance = rnd(0.2, 0.8)
    c.peds = {p1, p2}
    c.attacker, c.victim = p1, p2
    c.attacker_blip = blip_entity(p1, 1, "Attacker")
    return true
  end,
  on_scene = function(c)
    if alive(c.attacker) then
      if person(c.attacker).compliance < 0.4 then P.api.start_pursuit({c.attacker})
      else N.CLEAR_PED_TASKS(c.attacker) N.TASK_HANDS_UP(c.attacker, -1, me(), -1, false) note("The attacker stopped. Cuff them (~b~Y~s~)") end
    end
    if alive(c.victim) then N.CLEAR_PED_TASKS(c.victim) N.TASK_COWER(c.victim, 8000) end
  end,
  tick = function(c)
    if not c.attacker then return end
    local cuffed = false
    for _, pr in ipairs(P.prisoners) do if pr.ped == c.attacker then cuffed = true end end
    if cuffed or not alive(c.attacker) then return "attacker dealt with" end
    if c.on_scene_done and not P.pursuit and not exists(c.attacker) then return "attacker gone" end
  end,
  on_end = function(c) remove_blip(c.attacker_blip) end,
}

local function offer_call(force_type)
  local keys, total = {}, 0
  for k, c in pairs(calls) do keys[#keys + 1] = k total = total + c.weight end
  table.sort(keys)
  local pick = force_type
  if not pick then
    local r = math.random() * total
    for _, k in ipairs(keys) do r = r - calls[k].weight if r <= 0 then pick = k break end end
  end
  local def = calls[pick or keys[1]]
  local c = setmetatable({type = pick, def = def}, {__index = def})
  if not def.setup(c) then return false end
  c.area = N.ADD_BLIP_FOR_RADIUS(c.where.X, c.where.Y, c.where.Z, 120.0)
  N.SET_BLIP_COLOUR(c.area, 5)
  N.SET_BLIP_ALPHA(c.area, 90)
  P.offer = {call = c, until_t = now() + config.offer_window * 1000}
  note("~y~Dispatch:~s~ " .. def.name .. ". ~b~Y~s~ respond, ~b~U~s~ decline")
  N.PLAY_SOUND_FRONTEND(-1, "Menu_Accept", "Phone_SoundSet_Default", true)
  return true
end
P.api.offer_call = offer_call

function P.api.accept_call()
  local o = P.offer
  if not o then return end
  P.offer = nil
  local c = o.call
  c.route = N.ADD_BLIP_FOR_COORD(c.where.X, c.where.Y, c.where.Z)
  N.SET_BLIP_ROUTE(c.route, true)
  c.accepted = now()
  P.call = c
  note("Responding to: " .. c.def.name)
end
local function decline_call(silent)
  local o = P.offer
  if not o then return end
  remove_blip(o.call.area)
  P.offer = nil
  if not silent then note("Call passed to another unit") end
  next_call_time(config.call_interval)
end
P.api.decline_call = decline_call

local function update_call()
  if P.offer then
    if key.pressed(config.keys.accept) then P.api.accept_call()
    elseif key.pressed(config.keys.decline) or now() > P.offer.until_t then decline_call(now() <= P.offer.until_t) end
    return
  end
  local c = P.call
  if not c then
    if P.on_duty and P.available and not P.stop and not P.pursuit and P.next_call and now() > P.next_call then
      if not offer_call() then next_call_time({20, 40}) end
    end
    return
  end
  local d = dist(pos(me()), c.where)
  if not c.spawned and d < 220.0 then
    c.spawned = true
    if not c.approach(c) then return clear_call("could not set up") end
    remove_blip(c.route)
  end
  if c.spawned and not c.on_scene_done and d < 45.0 then
    c.on_scene_done = true
    remove_blip(c.area) c.area = nil
    if c.on_scene then c.on_scene(c) end
  end
  if c.spawned and c.tick then
    local done = c.tick(c)
    if done then return clear_call(done) end
  end
  if now() - c.accepted > 10 * 60 * 1000 then clear_call("timed out") end
end

--- input: interact (Y) -------------------------------------------------------------------------

local hold = {target = 0, since = 0}
local function progress_bar(frac, label)
  S.UI.DrawRect(0.5, 0.88, 0.16, 0.012, 0, 0, 0, 160)
  S.UI.DrawRect(0.42 + 0.08 * frac, 0.88, 0.16 * frac, 0.012, 80, 160, 255, 230)
  if label then S.UI.DrawText(label, 0.5, 0.855, 0.35, 255, 255, 255, 230, 4, true, true) end
end

local function update_interact()
  local p = me()
  local on_foot = not Nb.IS_PED_IN_ANY_VEHICLE(p, false)
  local k = config.keys.interact
  -- Gunpoint: aim at a suspect or stopped ped and hold Y.
  local aimed = native.ref()
  if Nb.GET_ENTITY_PLAYER_IS_FREE_AIMING_AT(pl(), aimed) and key.down(k) then
    local t = aimed:int()
    if Nb.IS_ENTITY_A_PED(t) and alive(t) and dist(pos(t), pos(p)) < 15.0 then
      if hold.target ~= t then hold.target, hold.since = t, now() end
      local need = 1500 + (1 - person(t).compliance) * 1500
      progress_bar(math.min(1, (now() - hold.since) / need), "Ordering to surrender")
      if now() - hold.since > need then
        hold.target = 0
        if person(t).compliance < 0.25 and chance(0.5) then P.api.start_pursuit({t}) else P.api.surrender_ped(t) end
      end
      return
    end
  end
  if not key.down(k) then hold.target = 0 end
  if not key.pressed(k) or Menu.IsOpen() then return end
  local me_p = pos(p)
  -- Cuff a surrendered/hands-up ped nearby.
  local function near(e, r) return alive(e) and dist(pos(e), me_p) < r end
  if P.pursuit then
    for _, s in ipairs(P.pursuit.suspects) do
      if s.state == "surrendered" and near(s.ped, 2.5) then return cuff(s.ped) end
    end
  end
  if P.call and P.call.attacker and near(P.call.attacker, 2.5) and on_foot then
    local cuffed = false
    for _, pr in ipairs(P.prisoners) do if pr.ped == P.call.attacker then cuffed = true end end
    if not cuffed then return cuff(P.call.attacker) end
  end
  -- Put a following prisoner in the nearest police car.
  for _, pr in ipairs(P.prisoners) do
    if pr.state == "following" and on_foot then
      local v = N.GET_CLOSEST_VEHICLE(me_p.X, me_p.Y, me_p.Z, 6.0, 0, 70)
      if v ~= 0 and Nb.IS_VEHICLE_SEAT_FREE(v, 1) then return seat_prisoner(pr, v) end
    end
  end
  -- Talk to the stopped driver / pedestrian.
  if P.stop and P.stop.state == "stopped" and near(P.stop.ped, 4.0) and on_foot then
    return Menu.Open(interaction_menu())
  end
  -- Stop a pedestrian on foot.
  if P.on_duty and on_foot and not P.stop then
    local out = native.ref()
    if Nb.GET_CLOSEST_PED(me_p.X, me_p.Y, me_p.Z, 3.0, true, true, out, false, true, -1) then
      local q = out:int()
      if q ~= 0 and q ~= p and alive(q) and not Nb.IS_PED_IN_ANY_VEHICLE(q, false) and N.GET_PED_TYPE(q) ~= 6 then
        return stop_pedestrian(q)
      end
    end
  end
end

--- menu ----------------------------------------------------------------------------------------

local function build_menu()
  local m = Menu.new("Beat Patrol", P.on_duty and "ON DUTY" or "OFF DUTY")
  if not P.on_duty then
    m:Action("Go on duty", function() Menu.Close() P.api.go_on_duty() end)
    return m
  end
  m:Toggle("Available for calls", P.available, function(v) P.available = v end)
  if P.offer then
    m:Action("Accept call", function() Menu.Close() P.api.accept_call() end)
    m:Action("Decline call", function() decline_call() end)
  elseif not P.call then
    m:Action("Request a call now", function() Menu.Close() P.next_call = 0 end)
  else
    m:Action("End current call", function() Menu.Close() clear_call("ended by officer") end)
  end
  m:Action("Traffic stop on the car ahead", function() Menu.Close() P.api.start_traffic_stop() end)
  if P.stop then m:Action("End the stop", function() Menu.Close() end_stop(true) end) end
  m:Action("Request backup", function() Menu.Close() P.api.request_backup() end)
  if #P.units > 0 then m:Action("Dismiss backup", function() P.api.dismiss_backup() end) end
  if P.pursuit then m:Action("Call off the pursuit", function() Menu.Close() end_pursuit(false) end) end
  m:Action("New patrol car", function() Menu.Close() remove_blip(duty.car_blip) release_vehicle(duty.car) spawn_patrol_car() end)
  m:Action("Go off duty", function() Menu.Close() P.api.go_off_duty() end)
  return m
end

--- main loop -------------------------------------------------------------------------------------

for _, s in ipairs(stations) do
  local b = N.ADD_BLIP_FOR_COORD(s[2], s[3], s[4])
  N.SET_BLIP_SPRITE(b, 60)
  N.SET_BLIP_COLOUR(b, 3)
  N.SET_BLIP_AS_SHORT_RANGE(b, true)
  S.Blip.wrap(b).Name = "Police station"
  duty.station_blips[#duty.station_blips + 1] = b
end
note("Beat Patrol loaded: ~b~F12~s~ menu, or go to a police station")

local last_error = 0
local function frame()
  flush_notes()
  if key.pressed(config.keys.menu) then
    if Menu.IsOpen() then Menu.Close() else Menu.Open(build_menu()) end
  end
  Menu.Update(nil, build_menu)  -- (built each time: it depends on duty; listed in the Mods menu)
  local p = me()
  if not P.on_duty then
    local s = near_station(6.0)
    if s then
      help("Press ~b~Y~s~ to go on duty at " .. s[1])
      if key.pressed(config.keys.interact) then P.api.go_on_duty() end
    end
    return
  end
  -- Duty rules every frame.
  N.CLEAR_PLAYER_WANTED_LEVEL(pl())
  if Nb.IS_ENTITY_DEAD(p) then end_everything("officer down") return end
  if exists(duty.car) and duty.car_blip ~= 0 then
    N.SET_BLIP_ALPHA(duty.car_blip, Nb.IS_PED_IN_VEHICLE(p, duty.car, false) and 0 or 255)
  end
  if key.pressed(config.keys.stop) and not P.stop and Nb.IS_PED_IN_ANY_POLICE_VEHICLE(p) then P.api.start_traffic_stop()
  elseif key.pressed(config.keys["end"]) then
    if P.pursuit then end_pursuit(false) elseif P.stop then end_stop(true) elseif P.call then clear_call("ended by officer") end
  end
  update_call()
  update_stop()
  update_pursuit()
  update_prisoners()
  update_interact()
  if P.offer then help("Dispatch: ~b~Y~s~ respond, ~b~U~s~ decline") end
end

function tick()
  local ok, err = pcall(frame)
  if not ok and now() - last_error > 2000 then
    last_error = now()
    log("error: " .. tostring(err))
  end
end
