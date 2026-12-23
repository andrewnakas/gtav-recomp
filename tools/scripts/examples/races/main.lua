-- Street Races: an original example mod in the spirit of the popular PC street racing scripts.
--
-- N opens the menu (change it in `config`; also in the controller's Mods menu). In a car:
--   Mode: Race (against rivals), Time trial (alone, against medal times and the ghost of your
--   best run) or Knockout (the last racer is knocked out as the leader reaches set checkpoints).
--   Track: four city tracks, three of your own, or a random sprint from where you are.
--   Then Start: the grid, 3-2-1, go. Drive through every checkpoint (the yellow route shows the
--   way). The HUD shows position, checkpoint, lap, time, the split against your best run and a
--   leaderboard; a results board follows the finish.
--   Options: rivals (1-7), skill, catch-up, traffic, cops, boost (hold Left Shift), laps.
--   Money: the entry fee (1st takes three times it, 2nd one and a half with three or more
--   racers) and a side bet on yourself (pays double if you win). Cops double the prize.
--   Challenge the car ahead: a one-on-one sprint against the driver in front, rolling start.
--   Your record: races, wins, podiums, money won and reputation.
--   Record a track: drive, and Shift + N drops a checkpoint where you are; save it (three slots).
-- Leaving your car for 10 s, or wrecking it, is a DNF.

local Menu = require("menu")
local ui = require("ui")
local R = require("races_shared")

local config = {menu_key = "N", add_mod = "Left Shift", boost_key = "Left Shift", checkpoint_radius = 10.0,
  board_seconds = 8, ghost_ms = 500, boost_seconds = 3.0, boost_recharge_seconds = 15.0}
local TRACKS = {
  {id = "downtown", name = "Downtown Sprint", laps = 1, points = {
    {195.0, -934.0, 30.0}, {398.0, -850.0, 29.0}, {401.0, -600.0, 29.0}, {245.0, -560.0, 43.0}, {90.0, -420.0, 41.0},
    {-110.0, -270.0, 45.0}, {-290.0, -180.0, 39.0}, {-470.0, -100.0, 39.0}}},
  {id = "beach", name = "Beach Run", laps = 1, points = {
    {-1630.0, -890.0, 9.0}, {-1440.0, -1020.0, 5.0}, {-1270.0, -1170.0, 5.0}, {-1170.0, -1380.0, 5.0},
    {-1060.0, -1590.0, 5.0}, {-950.0, -1830.0, 19.0}, {-900.0, -2100.0, 9.0}, {-1010.0, -2440.0, 14.0}}},
  {id = "circuit", name = "Mission Row Circuit", laps = 2, loop = true, points = {
    {200.0, -1000.0, 29.0}, {400.0, -1050.0, 29.0}, {460.0, -900.0, 28.0}, {400.0, -760.0, 29.0},
    {230.0, -740.0, 33.0}, {120.0, -900.0, 30.0}}},
  {id = "eastside", name = "East Side Dash", laps = 1, points = {
    {780.0, -1000.0, 26.0}, {950.0, -980.0, 39.0}, {1150.0, -730.0, 57.0}, {1190.0, -480.0, 66.0},
    {1100.0, -240.0, 69.0}, {950.0, -170.0, 73.0}, {780.0, -50.0, 80.0}}},
}
local RANDOM = 8  -- TRACKS[5..7] are the recorded ones, TRACKS[8] the random sprint
local RIVAL_CARS = {"BANSHEE", "CARBONIZZARE", "COQUETTE", "FELTZER2", "RAPIDGT", "NINEF", "SURANO", "ELEGY2",
  "SULTAN", "BUFFALO", "DOMINATOR", "PENUMBRA", "FUTO"}
local DRIVERS = {"A_M_Y_STLAT_01", "A_M_Y_SKATER_01", "A_M_Y_HIPSTER_01", "A_F_Y_HIPSTER_02", "A_M_Y_BUSINESS_02"}
local NAMES = {"Kade", "Mira", "Tobi", "Rex", "Juno", "Dax", "Nia", "Vik"}
local FEES = {0, 500, 2000, 10000}
local BETS = {0, 1000, 5000, 25000}
local MODES = {"Race", "Time trial", "Knockout"}
local RACE, TRIAL, KNOCKOUT = 1, 2, 3
local SKILL = {{name = "Easy", ability = 0.5, aggression = 0.3, speed = 32.0},
  {name = "Normal", ability = 0.8, aggression = 0.6, speed = 45.0},
  {name = "Hard", ability = 1.0, aggression = 0.9, speed = 60.0}}
local TRAFFIC = {"Normal", "Light", "None"}
local LAPS = {0, 1, 2, 3, 5}       -- 0 = the track's own
local LENGTHS = {1000, 2000, 3500}  -- random sprint, metres
R.TRACKS, R.config, R.RIVAL_CARS, R.FEES, R.BETS, R.RANDOM = TRACKS, config, RIVAL_CARS, FEES, BETS, RANDOM
R.RACE, R.TRIAL, R.KNOCKOUT = RACE, TRIAL, KNOCKOUT

-- The setup, kept between sessions.
local setup = {mode = RACE, track = 1, rivals = 3, fee = 2, bet = 1, skill = 2, catchup = true, traffic = 1,
  cops = false, boost = true, laps = 1, length = 2}
local ORDER = {"mode", "track", "rivals", "fee", "bet", "skill", "catchup", "traffic", "cops", "boost", "laps", "length"}
do
  local i = 0
  for v in storage.get("setup", ""):gmatch("[^,]+") do
    i = i + 1
    local k = ORDER[i]
    if k then
      if type(setup[k]) == "boolean" then setup[k] = v == "1" else setup[k] = tonumber(v) or setup[k] end
    end
  end
  if setup.track > #TRACKS + 4 then setup.track = 1 end
end
local function save_setup()
  local parts = {}
  for i, k in ipairs(ORDER) do
    local v = setup[k]
    if type(v) == "boolean" then parts[i] = v and "1" or "0" else parts[i] = tostring(v) end
  end
  storage.set("setup", table.concat(parts, ","))
end
R.setup = setup

local race = nil   -- see start_race
R.race = function() return race end

local function me() return N.PLAYER_PED_ID() end
local function notify(text)
  R.last_notice = text  -- (for tests)
  N.BEGIN_TEXT_COMMAND_THEFEED_POST("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(text)
  N.END_TEXT_COMMAND_THEFEED_POST_TICKER(false, false)
end
local function beep(name, set) N.PLAY_SOUND_FRONTEND(-1, name, set or "HUD_MINI_GAME_SOUNDSET", true) end
local function driving()
  local p = me()
  if not Nb.IS_PED_IN_ANY_VEHICLE(p, false) then return nil end
  local v = N.GET_VEHICLE_PED_IS_IN(p, false)
  if N.GET_PED_IN_VEHICLE_SEAT(v, -1) ~= p then return nil end
  return v
end
local CHARACTERS = {[0x0D7114C9] = 0, [0x9B22DBAF] = 1, [0x9B810FA2] = 2}
local function cash_stat()
  local c = CHARACTERS[N.GET_ENTITY_MODEL(me()) & 0xFFFFFFFF]
  return c and joaat("SP" .. c .. "_TOTAL_CASH")
end
local function cash()
  local s = cash_stat()
  if not s then return 0 end
  local r = native.ref()
  N.STAT_GET_INT(s, r, -1)
  return r:int()
end
local function add_cash(n) local s = cash_stat() if s then N.STAT_SET_INT(s, cash() + n, true) end end
R.cash, R.add_cash = cash, add_cash
local function load_model(m)
  if not Nb.IS_MODEL_IN_CDIMAGE(m) then return false end
  N.REQUEST_MODEL(m)
  local t0 = game.time()
  while not Nb.HAS_MODEL_LOADED(m) do
    if game.time() - t0 > 5000 then return false end
    wait(0)
  end
  return true
end
local function heading_to(x1, y1, x2, y2) return (math.deg(math.atan(x1 - x2, y2 - y1)) + 360) % 360 end
local function fmt(s)
  if not s then return "--" end
  return string.format("%d:%05.2f", math.floor(s / 60), s % 60)
end
R.fmt = fmt

-- The nearest road point (once the road data around it is loaded: near the player).
local function snap(p, major)
  if p.snapped then return end
  -- The start (major): a main road, with room for the grid, if there is one close by.
  if major then
    local mp = native.ref()
    if Nb.GET_CLOSEST_MAJOR_VEHICLE_NODE(p[1], p[2], p[3], mp, 3.0, 0) then
      local x, y, z = mp:vec()
      if (x - p[1]) ^ 2 + (y - p[2]) ^ 2 < 120 * 120 and math.abs(z - p[3]) < 6.0 then
        p[1], p[2], p[3] = x, y, z
        p.snapped = true
        return
      end
    end
  end
  -- The nearest road at about the point's height (not a garage or tunnel below it, nor a bridge
  -- above), else the nearest road. (Until the road data there is loaded the search finds far-off
  -- nodes: those are refused, and it tries again later.)
  local pos, best = native.ref(), nil
  for n = 1, 8 do
    if not Nb.GET_NTH_CLOSEST_VEHICLE_NODE(p[1], p[2], p[3], n, pos, 1, 3.0, 0) then break end
    local x, y, z = pos:vec()
    if (x - p[1]) ^ 2 + (y - p[2]) ^ 2 < 80 * 80 then
      if math.abs(z - p[3]) < 6.0 then best = {x, y, z} break end
      best = best or {x, y, z}
    end
  end
  if best then p[1], p[2], p[3] = best[1], best[2], best[3] p.snapped = true end
end
R.snap = snap

--- career -----------------------------------------------------------------------------------------

local career = {races = 0, wins = 0, podiums = 0, earned = 0, rep = 0}
local CAREER = {"races", "wins", "podiums", "earned", "rep"}
do
  local i = 0
  for v in storage.get("career", ""):gmatch("[^,]+") do i = i + 1 if CAREER[i] then career[CAREER[i]] = tonumber(v) or 0 end end
end
local function save_career()
  local parts = {}
  for i, k in ipairs(CAREER) do parts[i] = tostring(career[k]) end
  storage.set("career", table.concat(parts, ","))
end
local function tier()
  if career.rep >= 400 then return "Legend" elseif career.rep >= 150 then return "Pro"
  elseif career.rep >= 50 then return "Regular" end
  return "Rookie"
end
R.career, R.tier = career, tier

--- recorded tracks, the random sprint -------------------------------------------------------------

local function parse_points(line)
  local pts = {}
  for x, y, z in line:gmatch("(%-?[%d.]+),(%-?[%d.]+),(%-?[%d.]+)") do pts[#pts + 1] = {tonumber(x), tonumber(y), tonumber(z), snapped = true} end
  return pts
end
for slot = 1, 3 do
  TRACKS[4 + slot] = {id = "custom" .. slot, name = "My track " .. slot, laps = 1,
    points = parse_points(storage.get("track" .. slot, "")), custom = true}
end
TRACKS[RANDOM] = {id = "random", name = "Random sprint", laps = 1, points = {}, random = true}

-- A sprint of about `length` metres along the roads from x, y, z heading h: road points about
-- 220 m apart, each turning a little from the last (the path data is loaded as it goes).
local function gen_route(x, y, z, h, length)
  local pts, dist, tries = {}, 0.0, 0
  local out, hd = native.ref(), native.ref()
  if Nb.GET_CLOSEST_VEHICLE_NODE_WITH_HEADING(x, y, z, out, hd, 1, 3.0, 0) then
    local nx, ny, nz = out:vec()
    if (nx - x) ^ 2 + (ny - y) ^ 2 < 40 * 40 then x, y, z = nx, ny, nz end
  end
  pts[1] = {x, y, z, snapped = true}
  while dist < length and tries < 40 do
    tries = tries + 1
    local a = math.rad(h + (math.random() - 0.5) * 70.0)
    local ax, ay = x - math.sin(a) * 220.0, y + math.cos(a) * 220.0
    local t0 = game.time()
    while not Nb.ARE_NODES_LOADED_FOR_AREA(ax - 80, ay - 80, ax + 80, ay + 80) and game.time() - t0 < 1500 do
      N.LOAD_ALL_PATH_NODES(true)
      wait(0)
    end
    if Nb.GET_CLOSEST_VEHICLE_NODE_WITH_HEADING(ax, ay, z, out, hd, 1, 3.0, 0) then
      local nx, ny, nz = out:vec()
      local d = math.sqrt((nx - x) ^ 2 + (ny - y) ^ 2)
      local back = false  -- (no doubling back over an earlier point)
      for i = 1, #pts - 1 do if (nx - pts[i][1]) ^ 2 + (ny - pts[i][2]) ^ 2 < 150 * 150 then back = true end end
      if (nx - ax) ^ 2 + (ny - ay) ^ 2 < 70 * 70 and d > 120 and not back then
        local travel = heading_to(x, y, nx, ny)
        local nh = hd:float()
        if math.abs(((nh - travel + 540) % 360) - 180) > 90 then nh = (nh + 180) % 360 end
        pts[#pts + 1] = {nx, ny, nz, snapped = true}
        dist = dist + d
        x, y, z, h = nx, ny, nz, nh
      end
    end
  end
  return pts, dist
end
R.gen_route = gen_route

local recording = nil
R.recording = function() return recording end
local function add_point()
  if not recording then return end
  local x, y, z = Nv.GET_ENTITY_COORDS(me(), true)
  recording[#recording + 1] = {x, y, z, snapped = true}
  beep("CHECKPOINT_NORMAL")
  notify(string.format("Checkpoint %d", #recording))
end
R.add_point = add_point
local function save_recording(slot)
  if not recording or #recording < 2 then notify("A track needs two checkpoints or more") return false end
  local parts = {}
  for i, p in ipairs(recording) do parts[i] = string.format("%.1f,%.1f,%.1f", p[1], p[2], p[3]) end
  storage.set("track" .. slot, table.concat(parts, ";"))
  TRACKS[4 + slot].points = recording
  R.saved_track = table.concat(parts, ";")
  recording = nil
  notify("Saved as My track " .. slot)
  return true
end
R.save_recording = save_recording
R.start_recording = function() recording = {} notify("Recording: Shift + N drops a checkpoint") end

--- ghosts and splits ------------------------------------------------------------------------------
-- A run is sampled every config.ghost_ms: "x,y,z,heading;" in storage keys of at most 4 KB each.

local GHOST_KEYS = 6
local function save_ghost(id, model, samples)
  local chunks, cur = {}, {}
  local size = 0
  for _, s in ipairs(samples) do
    local item = string.format("%.1f,%.1f,%.1f,%d;", s[1], s[2], s[3], math.floor(s[4] + 0.5))
    if size + #item > 4000 then chunks[#chunks + 1] = table.concat(cur) cur, size = {}, 0 end
    cur[#cur + 1] = item
    size = size + #item
  end
  if #cur > 0 then chunks[#chunks + 1] = table.concat(cur) end
  if #chunks > GHOST_KEYS then return false end  -- (too long a run to keep)
  for i = 1, GHOST_KEYS do storage.set("ghost." .. id .. "." .. i, chunks[i] or "") end
  storage.set("ghostm." .. id, model)
  return true
end
local function load_ghost(id)
  local samples = {}
  for i = 1, GHOST_KEYS do
    for x, y, z, h in storage.get("ghost." .. id .. "." .. i, ""):gmatch("(%-?[%d.]+),(%-?[%d.]+),(%-?[%d.]+),(%-?%d+);") do
      samples[#samples + 1] = {tonumber(x), tonumber(y), tonumber(z), tonumber(h)}
    end
  end
  if #samples < 2 then return nil end
  return {model = storage.get("ghostm." .. id, 0), samples = samples}
end
R.load_ghost = load_ghost
local function load_splits(id)
  local s = {}
  for v in storage.get("splits." .. id, ""):gmatch("[^,]+") do s[#s + 1] = tonumber(v) end
  return s
end

--- the race ---------------------------------------------------------------------------------------

local function release(r)
  if r.blip then N.REMOVE_BLIP(native.ref(r.blip)) r.blip = nil end
  if Nb.DOES_ENTITY_EXIST(r.ped) and not Nb.IS_ENTITY_DEAD(r.ped) and Nb.DOES_ENTITY_EXIST(r.car) then
    N.TASK_VEHICLE_DRIVE_WANDER(r.ped, r.car, 20.0, 786603)
  end
end

local function cleanup()
  if not race then return end
  if race.cp then N.DELETE_CHECKPOINT(race.cp) end
  if race.blip then N.REMOVE_BLIP(native.ref(race.blip)) end
  if race.ghost and Nb.DOES_ENTITY_EXIST(race.ghost.car) then N.DELETE_VEHICLE(native.ref(race.ghost.car)) end
  for _, r in ipairs(race.rivals) do
    if r.blip then N.REMOVE_BLIP(native.ref(r.blip)) end
    if Nb.DOES_ENTITY_EXIST(r.ped) then N.SET_PED_AS_NO_LONGER_NEEDED(native.ref(r.ped)) end
    if Nb.DOES_ENTITY_EXIST(r.car) then N.SET_VEHICLE_AS_NO_LONGER_NEEDED(native.ref(r.car)) end
  end
  if Nb.DOES_ENTITY_EXIST(race.car) then N.FREEZE_ENTITY_POSITION(race.car, false) end
  race = nil
end
R.cleanup = cleanup

-- Checkpoints are numbered from 2 (1 is the start line). A sprint ends at its last point; a lap
-- race ends back at the start line after the last lap.
local function total(rc) return rc.laps == 1 and #rc.points or #rc.points * rc.laps + 1 end
local function point(rc, n) return rc.points[(n - 1) % #rc.points + 1] end
R.total = total

local function show_next()
  if race.cp then N.DELETE_CHECKPOINT(race.cp) race.cp = nil end
  local n = race.next
  if n > total(race) then return end
  local p = point(race, n)
  snap(p)
  local last = n == total(race)
  local q = last and p or point(race, n + 1)
  race.cp = N.CREATE_CHECKPOINT(last and 4 or 0, p[1], p[2], p[3] - 1.0, q[1], q[2], q[3], config.checkpoint_radius,
    255, 200, 40, 160, 0)
  N.SET_CHECKPOINT_CYLINDER_HEIGHT(race.cp, 6.0, 6.0, config.checkpoint_radius)
  if race.blip then N.REMOVE_BLIP(native.ref(race.blip)) end
  race.blip = N.ADD_BLIP_FOR_COORD(p[1], p[2], p[3])
  N.SET_BLIP_COLOUR(race.blip, 5)
  N.SET_BLIP_ROUTE(race.blip, true)
  N.SET_BLIP_ROUTE_COLOUR(race.blip, 5)
  if last then N.SET_BLIP_SPRITE(race.blip, 38) end
end

-- How fast a rival may drive: the skill's speed, eased off when it is well ahead of you and
-- pushed when well behind (with catch-up on).
local function rival_speed(r)
  local s = SKILL[race.skill].speed
  if race.catchup then
    if r.next > race.next + 1 then s = s * 0.8 elseif r.next < race.next - 1 then s = s * 1.25 end
  end
  return s
end

local function rival_drive(r)
  local p = point(race, r.next)
  if (r.stuck or 0) >= 3 then
    -- Wedged (against a wall, a car or the player): put it back on the road 20 m on, facing the way.
    local x, y, z = Nv.GET_ENTITY_COORDS(r.car, true)
    local dx, dy = p[1] - x, p[2] - y
    local d = math.sqrt(dx * dx + dy * dy)
    if d > 1.0 then
      local f = math.min(20.0, d) / d
      local pos, h = native.ref(), native.ref()
      if Nb.GET_CLOSEST_VEHICLE_NODE_WITH_HEADING(x + dx * f, y + dy * f, z, pos, h, 1, 3.0, 0) then
        local nx, ny, nz = pos:vec()
        N.SET_ENTITY_COORDS(r.car, nx, ny, nz, false, false, false, false)
        N.SET_ENTITY_HEADING(r.car, h:float())
        N.SET_VEHICLE_ON_GROUND_PROPERLY(r.car)
      end
    end
    r.stuck = 0
  end
  local speed = rival_speed(r)
  if (r.stuck or 0) >= 2 then  -- (the long-range route didn't get it moving: drive straight at it)
    N.TASK_VEHICLE_DRIVE_TO_COORD(r.ped, r.car, p[1], p[2], p[3], speed, 1, N.GET_ENTITY_MODEL(r.car), 786469, 8.0, 1.0)
  else
    N.TASK_VEHICLE_DRIVE_TO_COORD_LONGRANGE(r.ped, r.car, p[1], p[2], p[3], speed, 786469, 8.0)
  end
  r.speed = speed
  r.check_at = game.time() + 3000
end

local function make_rival(car, ped, i)
  N.SET_DRIVER_ABILITY(ped, SKILL[race.skill].ability)
  N.SET_DRIVER_AGGRESSIVENESS(ped, SKILL[race.skill].aggression)
  N.SET_DRIVER_RACING_MODIFIER(ped, 1.0)
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(ped, true)
  N.SET_PED_KEEP_TASK(ped, true)
  N.SET_VEHICLE_IS_RACING(car, true)
  local blip = N.ADD_BLIP_FOR_ENTITY(car)
  N.SET_BLIP_COLOUR(blip, 1)
  N.SET_BLIP_SCALE(blip, 0.7)
  local r = {car = car, ped = ped, blip = blip, next = 2, name = NAMES[(i - 1) % #NAMES + 1]}
  race.rivals[#race.rivals + 1] = r
  race.all[#race.all + 1] = r
  return r
end

-- Track length (for the medal times).
local function length_of(rc)
  local d, n = 0.0, total(rc)
  for i = 2, n do
    local a, b = point(rc, i - 1), point(rc, i)
    d = d + math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
  end
  return d
end
-- Gold, silver and bronze: averages of 30, 25 and 20 m/s over the straight-line length (roads
-- are longer than the straight lines, so gold takes a good run).
local function medals_for(rc)
  local l = length_of(rc)
  return {math.floor(l / 30.0 * 2 + 0.5) / 2, math.floor(l / 25.0 * 2 + 0.5) / 2, math.floor(l / 20.0 * 2 + 0.5) / 2}
end
R.medals_for = medals_for

local function new_race(t, pts, v, mode, rolling)
  local laps = t.laps
  if (t.loop or t.custom) and LAPS[setup.laps] > 0 then laps = LAPS[setup.laps] end
  if t.random then laps = 1 end
  local fee = mode == TRIAL and 0 or FEES[setup.fee]
  local bet = mode == TRIAL and 0 or BETS[setup.bet]
  race = {track = t, points = pts, laps = laps, car = v, rivals = {}, next = 1, fee = fee, bet = bet, mode = mode,
    stage = "setup", finished = {}, out_since = nil, skill = setup.skill, catchup = setup.catchup,
    traffic = setup.traffic, cops = setup.cops and mode ~= TRIAL, boost = setup.boost and 1.0 or nil,
    rolling = rolling, samples = {}, splits = {}, knocked = 0}
  race.me = {name = "You", player = true, car = v}
  race.all = {race.me}
  return race
end

local function begin_countdown()
  local fee = race.fee + race.bet
  if fee > 0 then add_cash(-fee) end
  race.next = 2
  if race.mode == TRIAL and not race.track.random then
    race.medals = medals_for(race)
    race.best_splits = load_splits(race.track.id)
    local g = load_ghost(race.track.id)
    if g then
      local m = (g.model ~= 0 and load_model(g.model)) and g.model or N.GET_ENTITY_MODEL(race.car)
      load_model(m)
      local s = g.samples[1]
      local gc = N.CREATE_VEHICLE(m, s[1], s[2], s[3], s[4] + 0.0, false, false)
      if gc ~= 0 then
        N.SET_ENTITY_ALPHA(gc, 110, false)
        N.SET_ENTITY_COLLISION(gc, false, false)
        N.FREEZE_ENTITY_POSITION(gc, true)
        N.SET_ENTITY_INVINCIBLE(gc, true)
        race.ghost = {car = gc, samples = g.samples}
      end
      N.SET_MODEL_AS_NO_LONGER_NEEDED(m)
    end
  elseif not race.track.random then
    race.best_splits = load_splits(race.track.id)
  end
  show_next()
  race.go_at = game.time() + 4000
  race.stage = "grid"
end

local function start_race()
  local v = driving()
  if not v then notify("Get in a car to race") return false end
  local mode = setup.mode
  local t = TRACKS[setup.track]
  local fee = (mode == TRIAL) and 0 or FEES[setup.fee] + BETS[setup.bet]
  if fee > 0 and cash_stat() and cash() < fee then notify("~r~Not enough money for the entry fee and bet~s~") return false end
  local pts = {}
  if t.random then
    local x, y, z = Nv.GET_ENTITY_COORDS(v, true)
    notify("Finding a route...")
    pts = gen_route(x, y, z, Nf.GET_ENTITY_HEADING(v), LENGTHS[setup.length])
    if #pts < 3 then notify("~r~No route from here: try a bigger road~s~") return false end
  else
    if #t.points < 2 then notify("That track has no checkpoints yet") return false end
    for i, p in ipairs(t.points) do pts[i] = {p[1], p[2], p[3], snapped = p.snapped} end
  end
  cleanup()
  -- ("setup" until the grid is ready: the frame update leaves it alone while this waits.)
  new_race(t, pts, v, mode, false)
  -- The grid: behind the start, facing the first checkpoint (the start line is checkpoint 1 of
  -- the list; the race runs from 2, and a lap ends back at 1).
  N.DO_SCREEN_FADE_OUT(400)
  wait(500)
  local s = pts[1]
  N.REQUEST_COLLISION_AT_COORD(s[1], s[2], s[3])
  N.SET_ENTITY_COORDS(v, s[1], s[2], s[3] + 1.0, false, false, false, false)
  local t0 = game.time()
  while game.time() - t0 < 1500 or (game.time() - t0 < 5000
    and not Nb.ARE_NODES_LOADED_FOR_AREA(s[1] - 150, s[2] - 150, s[1] + 150, s[2] + 150)) do
    N.LOAD_ALL_PATH_NODES(true)
    wait(0)
  end
  snap(pts[1], true)
  snap(pts[2])
  local h = heading_to(s[1], s[2], pts[2][1], pts[2][2])
  local fx, fy = -math.sin(math.rad(h)), math.cos(math.rad(h))
  local rx, ry = fy, -fx
  -- Each slot behind the start, on the road there (the start can sit where a road meets a square:
  -- straight back from it could be the square), then a lane to the left or right.
  local function slot(i)  -- 0 = the player
    local row, side = math.floor(i / 2), (i % 2 == 0) and -1 or 1
    local bx, by, bz = s[1] - fx * (6 + row * 8), s[2] - fy * (6 + row * 8), s[3]
    local node = native.ref()
    if Nb.GET_CLOSEST_VEHICLE_NODE(bx, by, bz, node, 1, 3.0, 0) then
      local nx, ny, nz = node:vec()
      if (nx - bx) ^ 2 + (ny - by) ^ 2 < 20 * 20 and math.abs(nz - bz) < 4.0 then bx, by, bz = nx, ny, nz end
    end
    return bx + rx * side * 2.6, by + ry * side * 2.6, bz + 0.5
  end
  R.slot = slot
  local px, py, pz = slot(0)
  N.SET_ENTITY_COORDS(v, px, py, pz, false, false, false, false)
  N.SET_ENTITY_HEADING(v, h)
  N.SET_VEHICLE_ON_GROUND_PROPERLY(v)
  N.FREEZE_ENTITY_POSITION(v, true)
  if mode ~= TRIAL then
    local driver_model = joaat(DRIVERS[1])
    for i = 1, setup.rivals do
      local model = joaat(RIVAL_CARS[math.random(#RIVAL_CARS)])
      if not load_model(model) then model = joaat("BANSHEE") load_model(model) end
      driver_model = joaat(DRIVERS[math.random(#DRIVERS)])
      load_model(driver_model)
      local x, y, z = slot(i)
      local car = N.CREATE_VEHICLE(model, x, y, z, h, false, false)
      if car ~= 0 then
        N.SET_VEHICLE_ON_GROUND_PROPERLY(car)
        N.FREEZE_ENTITY_POSITION(car, true)
        N.SET_VEHICLE_COLOURS(car, math.random(0, 150), math.random(0, 150))
        make_rival(car, N.CREATE_PED_INSIDE_VEHICLE(car, 4, driver_model, -1, false, false), i)
      end
      N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
    end
    N.SET_MODEL_AS_NO_LONGER_NEEDED(driver_model)
  end
  begin_countdown()
  N.DO_SCREEN_FADE_IN(400)
  return true
end
R.start_race = start_race

-- One on one against the driver in front: a random sprint from here, rolling start.
local function challenge()
  local v = driving()
  if not v then notify("Get in a car to race") return false end
  local fee = FEES[setup.fee]
  if fee > 0 and cash_stat() and cash() < fee then notify("~r~Not enough money for the stake~s~") return false end
  -- The nearest car with a driver within 14 m of a point 14 m ahead.
  local x, y = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(v, 0.0, 14.0, 0.0)
  local other, ped, best = 0, 0, 14.0 * 14.0
  for _, veh in ipairs(world.vehicles()) do
    if veh ~= v then
      local vx, vy = Nv.GET_ENTITY_COORDS(veh, true)
      local d = (vx - x) ^ 2 + (vy - y) ^ 2
      if d < best then
        local dr = N.GET_PED_IN_VEHICLE_SEAT(veh, -1)
        if dr ~= 0 and not Nb.IS_PED_A_PLAYER(dr) and not Nb.IS_ENTITY_DEAD(dr) then other, ped, best = veh, dr, d end
      end
    end
  end
  if ped == 0 then notify("No driver in front of you to challenge") return false end
  local px, py, pz = Nv.GET_ENTITY_COORDS(v, true)
  notify("Finding a route...")
  local pts = gen_route(px, py, pz, Nf.GET_ENTITY_HEADING(v), LENGTHS[setup.length])
  if #pts < 3 then notify("~r~No route from here: try a bigger road~s~") return false end
  if not Nb.DOES_ENTITY_EXIST(other) or not Nb.DOES_ENTITY_EXIST(ped) then return false end
  cleanup()
  local saved = setup.bet
  setup.bet = 1  -- (no side bet in a street challenge: the stake is the bet)
  new_race(TRACKS[RANDOM], pts, v, RACE, true)
  setup.bet = saved
  N.SET_ENTITY_AS_MISSION_ENTITY(other, true, true)
  N.SET_ENTITY_AS_MISSION_ENTITY(ped, true, true)
  N.CLEAR_PED_TASKS(ped)
  N.TASK_VEHICLE_TEMP_ACTION(ped, other, 1, 4000)  -- (it waits for the start)
  make_rival(other, ped, math.random(#NAMES))
  begin_countdown()
  notify("~y~Street challenge~s~: first to the end of the route")
  return true
end
R.challenge = challenge

local function racers() return #race.all end

-- Standing: finished racers by place, then racers still in it by checkpoint and distance to the
-- next one, then the knocked-out ones (last out last).
local function progress_of(e)
  if e.place then return 1e12 - e.place end
  if e.out then return -1e12 + e.out end
  local car = e.car
  if not Nb.DOES_ENTITY_EXIST(car) then return -1e11 end
  local n = e.player and race.next or e.next
  local p = point(race, math.min(n, total(race) + 1))
  local x, y = Nv.GET_ENTITY_COORDS(car, true)
  return n * 1e6 - math.sqrt((x - p[1]) ^ 2 + (y - p[2]) ^ 2)
end
local function standings()
  local list = {}
  for i, e in ipairs(race.all) do list[i] = {e = e, v = progress_of(e)} end
  table.sort(list, function(a, b) return a.v > b.v end)
  local out = {}
  for i, s in ipairs(list) do out[i] = s.e end
  return out
end
local function position()
  if race.me.place then return race.me.place end
  for i, e in ipairs(standings()) do if e.player then return i end end
  return racers()
end
R.position = function() return race and position() end
R.standings = function() return race and standings() end

local function results_board(title)
  local rows = {}
  for i, e in ipairs(standings()) do
    local time = e.time and fmt(e.time) or (e.out and "OUT" or (e.dnf and "DNF" or "--"))
    rows[i] = {i, e.name, time, e.player}
  end
  R.board = {title = title, rows = rows, until_t = game.time() + config.board_seconds * 1000}
end

local function finish(result)  -- result: "finished", "dnf" or "out"
  local place = nil
  local elapsed = race.started and (game.time() - race.started) / 1000.0 or 0.0
  if result == "finished" then
    place = #race.finished + 1
    race.me.place, race.me.time = place, elapsed
    race.finished[#race.finished + 1] = race.me
  elseif result == "out" then
    race.knocked = race.knocked + 1
    race.me.out = race.knocked
  else
    race.me.dnf = true
  end
  race.player_place = place
  local msg
  local key = "best." .. race.track.id
  if not place then
    msg = result == "out" and "~r~Knocked out~s~" or "~r~DNF~s~"
  else
    msg = race.mode == TRIAL and string.format("Time %s", fmt(elapsed))
      or string.format("Finished %d of %d in %s", place, racers(), fmt(elapsed))
    if not race.track.random then
      local best = storage.get(key, 0)
      if race.laps == race.track.laps and (best == 0 or elapsed < best) then
        storage.set(key, elapsed)
        R.last_best = elapsed
        msg = msg .. "  ~y~new best time~s~"
        local parts = {}
        for i, s in ipairs(race.splits) do parts[i] = string.format("%.2f", s) end
        storage.set("splits." .. race.track.id, table.concat(parts, ","))
        R.ghost_saved = save_ghost(race.track.id, N.GET_ENTITY_MODEL(race.car), race.samples)
      end
    end
    if race.mode == TRIAL and race.medals then
      local names = {"~y~gold~s~", "silver", "bronze"}
      for i, m in ipairs(race.medals) do
        if elapsed <= m then
          msg = msg .. "  " .. names[i] .. " medal"
          R.last_medal = i
          career.rep = career.rep + (4 - i)
          local old = storage.get("medal." .. race.track.id, 0)
          if old == 0 or i < old then storage.set("medal." .. race.track.id, i) end
          break
        end
      end
    end
    local prize = 0
    if race.mode ~= TRIAL then
      if place == 1 then prize = race.fee * 3 elseif place == 2 and racers() >= 3 then prize = math.floor(race.fee * 1.5) end
      if race.cops then prize = prize * 2 end
      if place == 1 then prize = prize + race.bet * 2 end
      career.races = career.races + 1
      if place == 1 then career.wins = career.wins + 1 end
      if place <= 3 and racers() >= 3 then career.podiums = career.podiums + 1 end
      local rep = place == 1 and 10 or (place <= 3 and 5 or 2)
      career.rep = career.rep + rep * (race.cops and 2 or 1) + (racers() - 1)
    end
    if prize > 0 then add_cash(prize) msg = msg .. string.format("  ~g~+$%d~s~", prize) career.earned = career.earned + prize end
    R.last_prize = prize
  end
  if not place and race.mode ~= TRIAL then career.races = career.races + 1 end
  save_career()
  beep(place == 1 and "RACE_PLACED" or "CHECKPOINT_PERFECT", place == 1 and "HUD_AWARDS" or "HUD_MINI_GAME_SOUNDSET")
  notify(msg)
  R.last_result = {place = place, time = elapsed, result = result}
  if race.mode ~= TRIAL then results_board(MODES[race.mode] .. " - " .. race.track.name) end
  for _, r in ipairs(race.rivals) do release(r) end
  cleanup()
end
R.finish = function(result) if race then finish(result or "dnf") end end

-- Knockout: each time the leader has passed another `ko_every` checkpoints, the last racer still
-- in it is out. The last one standing wins.
local function knockout_step()
  if race.mode ~= KNOCKOUT or racers() < 2 then return end
  local active = {}
  for _, e in ipairs(standings()) do if not e.out and not e.place then active[#active + 1] = e end end
  if #active < 2 then return end
  local lead = active[1]
  local passed = (lead.player and race.next or lead.next) - 2
  if passed < (race.knocked + 1) * race.ko_every then return end
  local last = active[#active]
  race.knocked = race.knocked + 1
  if last.player then
    race.knocked = race.knocked - 1  -- (finish counts it)
    finish("out")
    return
  end
  last.out = race.knocked
  release(last)
  notify(last.name .. " is ~r~knocked out~s~")
  beep("CHECKPOINT_MISSED", "HUD_MINI_GAME_SOUNDSET")
  if #active - 1 == 1 then finish("finished") end  -- (you're the last one standing)
end

local function update_ghost(elapsed_ms)
  local g = race.ghost
  if not g then return end
  local f = elapsed_ms / config.ghost_ms
  local i = math.floor(f) + 1
  local a, b = g.samples[i], g.samples[i + 1]
  if not b then
    if Nb.DOES_ENTITY_EXIST(g.car) then N.DELETE_VEHICLE(native.ref(g.car)) end
    race.ghost = nil
    return
  end
  local k = f - (i - 1)
  local dh = ((b[4] - a[4] + 540) % 360) - 180
  N.SET_ENTITY_COORDS_NO_OFFSET(g.car, a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k,
    false, false, false)
  N.SET_ENTITY_HEADING(g.car, (a[4] + dh * k) % 360)
end

local function update_boost(car, dt)
  if not race.boost then return end
  if key.down(config.boost_key) and race.boost > 0 then
    local _, fwd = Nv.GET_ENTITY_SPEED_VECTOR(car, true)
    if fwd > 3.0 then
      N.SET_VEHICLE_FORWARD_SPEED(car, math.min(fwd + 28.0 * dt, 75.0))
      race.boost = math.max(0.0, race.boost - dt / config.boost_seconds)
      race.boosting = true
    end
  else
    race.boosting = false
    race.boost = math.min(1.0, race.boost + dt / config.boost_recharge_seconds)
  end
  ui.bar("BOOST", race.boost, 0.80, 0.81, {width = 0.12, colour = race.boosting and {255, 140, 0, 230} or {80, 170, 255, 220}})
end

local function draw_hud(t)
  local elapsed = (t - race.started) / 1000.0
  local cps = #race.points
  local lap = math.min(race.laps, math.floor((race.next - 2) / cps) + 1)
  if race.mode ~= TRIAL then
    ui.text(string.format("POS %d/%d", position(), racers()), 0.86, 0.58, {scale = 0.6, outline = true})
  end
  ui.text(string.format("CHECKPOINT %d/%d", race.next - 1, total(race) - 1), 0.86, 0.63, {scale = 0.35, outline = true})
  if race.laps > 1 then ui.text(string.format("LAP %d/%d", lap, race.laps), 0.86, 0.66, {scale = 0.35, outline = true}) end
  ui.text(fmt(elapsed), 0.86, 0.69, {scale = 0.45, outline = true})
  if race.medals then
    local next_medal = nil
    for i, m in ipairs(race.medals) do if elapsed <= m then next_medal = i break end end
    if next_medal then
      local names = {"GOLD", "SILVER", "BRONZE"}
      ui.text(names[next_medal] .. " " .. fmt(race.medals[next_medal]), 0.86, 0.73, {scale = 0.32, outline = true})
    end
  end
  if race.split_until and t < race.split_until then
    ui.text(race.split_text, 0.5, 0.2, {centre = true, scale = 0.55, outline = true, colour = race.split_colour})
  end
  -- The leaderboard.
  if race.mode ~= TRIAL and racers() > 1 then
    local list = standings()
    local rows = math.min(#list, 8)
    ui.box(0.012, 0.30, 0.13, 0.008 + rows * 0.026, {0, 0, 0, 140})
    for i = 1, rows do
      local e = list[i]
      local c = e.player and {255, 200, 40, 255} or (e.out and {140, 140, 140, 255} or {255, 255, 255, 255})
      ui.text(string.format("%d  %s%s", i, e.name, e.out and "  OUT" or (e.place and "  FIN" or "")), 0.018,
        0.302 + (i - 1) * 0.026, {scale = 0.3, colour = c})
    end
  end
end

local function passed_checkpoint(t)
  local elapsed = (t - race.started) / 1000.0
  race.splits[#race.splits + 1] = elapsed
  local best = race.best_splits and race.best_splits[#race.splits]
  if best then
    local d = elapsed - best
    race.split_text = string.format("%s%.2f", d <= 0 and "-" or "+", math.abs(d))
    race.split_colour = d <= 0 and {80, 230, 80, 255} or {240, 70, 70, 255}
    race.split_until = t + 2500
  end
end

local function update()
  if not race or race.stage == "setup" then return end
  local t = game.time()
  local car = race.car
  if race.traffic > 1 then
    local d = race.traffic == 2 and 0.3 or 0.0
    N.SET_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME(d)
    N.SET_RANDOM_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME(d)
    N.SET_PARKED_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME(d)
  end
  if not Nb.DOES_ENTITY_EXIST(car) or Nb.IS_ENTITY_DEAD(car) or Nb.IS_ENTITY_DEAD(me()) then finish("dnf") return end
  if race.stage == "grid" then
    local left = math.ceil((race.go_at - t) / 1000)
    if left ~= race.shown and left >= 1 and left <= 3 then race.shown = left beep("3_2_1", "HUD_MINI_GAME_SOUNDSET") end
    ui.text(left > 0 and tostring(math.min(left, 3)) or "GO", 0.5, 0.35, {centre = true, scale = 1.6, outline = true})
    if race.medals then
      ui.text(string.format("GOLD %s   SILVER %s   BRONZE %s", fmt(race.medals[1]), fmt(race.medals[2]), fmt(race.medals[3])),
        0.5, 0.46, {centre = true, scale = 0.4, outline = true})
    end
    if t >= race.go_at then
      race.stage, race.started, race.last_t, race.sample_at = "racing", t, t, t
      beep("GO", "HUD_MINI_GAME_SOUNDSET")
      N.FREEZE_ENTITY_POSITION(car, false)
      for _, r in ipairs(race.rivals) do
        N.FREEZE_ENTITY_POSITION(r.car, false)
        N.SET_VEHICLE_ENGINE_ON(r.car, true, true, false)
        rival_drive(r)
      end
      if race.mode == KNOCKOUT then race.ko_every = math.max(1, math.floor((total(race) - 1) / racers())) end
      if race.cops then
        N.SET_PLAYER_WANTED_LEVEL(N.PLAYER_ID(), 2, false)
        N.SET_PLAYER_WANTED_LEVEL_NOW(N.PLAYER_ID(), false)
      end
    end
    return
  end
  local dt = (t - race.last_t) / 1000.0
  race.last_t = t
  -- Out of the car too long: DNF.
  if not Nb.IS_PED_IN_VEHICLE(me(), car, false) then
    race.out_since = race.out_since or t
    if t - race.out_since > 10000 then finish("dnf") return end
  else
    race.out_since = nil
    update_boost(car, dt)
  end
  local x, y, z = Nv.GET_ENTITY_COORDS(car, true)
  -- The run, for a ghost.
  if t >= race.sample_at and #race.samples < 1500 then
    race.samples[#race.samples + 1] = {x, y, z, Nf.GET_ENTITY_HEADING(car)}
    race.sample_at = race.sample_at + config.ghost_ms
  end
  update_ghost(t - race.started)
  -- The player's checkpoint.
  local p = point(race, race.next)
  if not p.snapped and t >= (p.try_at or 0) and (x - p[1]) ^ 2 + (y - p[2]) ^ 2 < 400 * 400 then
    p.try_at = t + 500
    snap(p)
    if p.snapped then show_next() end
  end
  if (x - p[1]) ^ 2 + (y - p[2]) ^ 2 < config.checkpoint_radius ^ 2 and math.abs(z - p[3]) < 8 then
    passed_checkpoint(t)
    if race.next == total(race) then
      race.next = race.next + 1
      finish("finished")
      return
    end
    race.next = race.next + 1
    beep("CHECKPOINT_NORMAL")
    show_next()
  end
  -- Rivals.
  for _, r in ipairs(race.rivals) do
    if not r.place and not r.out and Nb.DOES_ENTITY_EXIST(r.car) and not Nb.IS_ENTITY_DEAD(r.car) then
      local rp = point(race, r.next)
      local rx, ry = Nv.GET_ENTITY_COORDS(r.car, true)
      if t > (r.check_at or 0) then
        -- Stuck (blocked on the grid, or no route yet)? Ask again; after two tries, drive straight.
        if Nf.GET_ENTITY_SPEED(r.car) < 2.0 then r.stuck = (r.stuck or 0) + 1 rival_drive(r)
        else
          r.stuck, r.check_at = 0, t + 3000
          local s = rival_speed(r)
          if s ~= r.speed then N.SET_DRIVE_TASK_CRUISE_SPEED(r.ped, s) r.speed = s end
        end
      end
      if (rx - rp[1]) ^ 2 + (ry - rp[2]) ^ 2 < 18 * 18 then
        r.stuck = 0
        r.next = r.next + 1
        if r.next > total(race) then
          race.finished[#race.finished + 1] = r
          r.place, r.time = #race.finished, (t - race.started) / 1000.0
          release(r)
        else
          rival_drive(r)
        end
      end
    end
  end
  knockout_step()
  if race then draw_hud(t) end
end

local function draw_board()
  local b = R.board
  if game.time() > b.until_t then R.board = nil return end
  local n = #b.rows
  ui.box(0.33, 0.25, 0.34, 0.07 + n * 0.03, {0, 0, 0, 170})
  ui.text(b.title, 0.5, 0.262, {centre = true, scale = 0.42, outline = true})
  for i, row in ipairs(b.rows) do
    local y = 0.305 + (i - 1) * 0.03
    local c = row[4] and {255, 200, 40, 255} or {255, 255, 255, 255}
    ui.text(string.format("%d", row[1]), 0.345, y, {scale = 0.34, colour = c})
    ui.text(row[2], 0.38, y, {scale = 0.34, colour = c})
    ui.text(row[3], 0.6, y, {scale = 0.34, colour = c})
  end
end

--- menu -------------------------------------------------------------------------------------------

local main = Menu.new("Street Races", "IN A CAR")
local names = {}
local function track_names()
  local medal_names = {" G", " S", " B"}
  for i, t in ipairs(TRACKS) do
    if t.random then
      names[i] = t.name
    else
      local best = storage.get("best." .. t.id, 0)
      local medal = storage.get("medal." .. t.id, 0)
      names[i] = t.name .. (best > 0 and ("  (best " .. fmt(best) .. (medal_names[medal] or "") .. ")") or "")
    end
  end
  return names
end
local function set(k) return function(_, i) setup[k] = i save_setup() end end
local function toggle(k) return function(v) setup[k] = v save_setup() end end
main:List("Mode", MODES, setup.mode, set("mode"))
main:List("Track", track_names(), setup.track, set("track"))
main:List("Entry fee", {"Free", "$500", "$2000", "$10000"}, setup.fee, set("fee"))
main:List("Side bet on you", {"None", "$1000", "$5000", "$25000"}, setup.bet, set("bet"))
main:Action("Start the race", function() Menu.Close() start_race() end)
main:Action("Challenge the car ahead", function() Menu.Close() challenge() end)
main:Action("Quit the race", function() if race then finish("dnf") end end)
local opts = Menu.new("Race options", "")
opts:List("Rivals", {"1", "2", "3", "4", "5", "6", "7"}, setup.rivals, set("rivals"))
opts:List("Rival skill", {"Easy", "Normal", "Hard"}, setup.skill, set("skill"))
opts:Toggle("Catch-up", setup.catchup, toggle("catchup"))
opts:List("Traffic", TRAFFIC, setup.traffic, set("traffic"))
opts:Toggle("Cops (double prize)", setup.cops, toggle("cops"))
opts:Toggle("Boost (hold Left Shift)", setup.boost, toggle("boost"))
opts:List("Laps (circuits)", {"Track's own", "1", "2", "3", "5"}, setup.laps, set("laps"))
opts:List("Random sprint", {"1 km", "2 km", "3.5 km"}, setup.length, set("length"))
main:Submenu("Race options", opts)
local record = Menu.new("Your record", "")
local rows = {record:Action("", nil), record:Action("", nil), record:Action("", nil), record:Action("", nil),
  record:Action("", nil)}
local function refresh_record()
  rows[1].label = string.format("Reputation: %d (%s)", career.rep, tier())
  rows[2].label = string.format("Races: %d", career.races)
  rows[3].label = string.format("Wins: %d", career.wins)
  rows[4].label = string.format("Podiums: %d", career.podiums)
  rows[5].label = string.format("Won: $%d", career.earned)
end
refresh_record()
main:Submenu("Your record", record)
local rec = Menu.new("Record a track", "SHIFT + N: CHECKPOINT")
rec:Action("Start recording", R.start_recording)
rec:Action("Drop a checkpoint here", add_point)
for slot = 1, 3 do rec:Action("Save as My track " .. slot, function() save_recording(slot) track_names() end) end
main:Submenu("Record a track", rec)
R.menus = {main = main, record = rec, options = opts, career = record}

function on_stop() cleanup() end

-- Calls to make from the mod itself (its storage: the test uses this to start a time trial
-- against the ghost a race saved).
local queued = {}
R.in_mod = function(fn) queued[#queued + 1] = fn end

local was_racing = false
function tick()
  if #queued > 0 then
    local fn = table.remove(queued, 1)
    local ok, err = pcall(fn)
    if not ok then log("queued call failed: " .. tostring(err)) end
  end
  if recording and key.down(config.add_mod) and key.pressed(config.menu_key) then
    add_point()
  else
    Menu.Update(config.menu_key, main)
  end
  local ok, err = pcall(update)
  if not ok then log("race failed: " .. tostring(err)) cleanup() end
  if was_racing and not race then track_names() refresh_record() end
  was_racing = race ~= nil
  if R.board then draw_board() end
end

log("Street Races loaded: " .. config.menu_key .. " opens the menu")
