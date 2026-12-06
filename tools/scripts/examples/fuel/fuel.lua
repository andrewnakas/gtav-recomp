-- fuel.lua: fuel per vehicle, a fuel bar, refuelling at gas stations and with the jerry can.
-- Port of LeFix Simple Fuel (C++, ScriptHook V) by LeFix, GPL-3.0:
-- https://github.com/ikt32/gta5-simplefuel. A derivative work, also under the GPL-3.0 (NOTES.md
-- lists what changed).
--
-- F2 opens the menu (keyboard, mouse or touch). In a car: stop at a gas station and press
-- ~INPUT_VEH_HANDBRAKE~ (Space) or use "Refuel here" in the menu. On foot with the jerry can
-- (WEAPON_PETROLCAN) facing a car: hold ~INPUT_CONTEXT~ (E) or use "Refuel with jerry can".
--
-- The original reads and writes the game's fuel level and RPM/throttle through memory offsets.
-- This build has no memory access, so the fuel level is Lua state per vehicle (lib/fuel_shared.lua
-- when installed, so other scripts can read it), consumption comes from speed and the accelerator,
-- and an empty tank switches the engine off and makes the car undriveable until refuelled.

local S = require("shvdn")
local Menu = require("menu")

local settings = {
  menu_key = "F2",
  touch_button = game.platform() == "ios" or game.platform() == "android",       -- a small "F" button on screen that opens the menu (phones)
  touch_x = 0.975, touch_y = 0.37,
  enabled = true,
  fuel_time = 6.0,            -- minutes until a full tank is gone at 100% consumption
  realistic = true,           -- refuelling takes time and the car must stand still
  input_mode = "Once",        -- "Auto", "Once" (press once), "Hold"
  liter_per_second = 6.0,
  jerry_capacity = 20.0,      -- litres in a full jerry can (4500 "ammo")
  max_fill_dist = 15.0,       -- metres from a station point
  max_fill_speed = 0.15,
  critical = 0.2,
  max_jerry_dist = 3.0,
  blips = "Auto",             -- "Off" (only the nearest when low), "On", "Auto" (while driving)
  blip_sprite = 361,          -- jerry can
  route = true,               -- GPS route to the nearest station when low
  dist_calc_ms = 5000,
  pay = true,
  gas_price = 1.0,            -- $ per litre
  low_note = true,
  low_audio = true,
  low_audio_interval = 20,    -- seconds, 0 = once
  bar = true,
  bar_x = 0.016, bar_y = 0.990, bar_w = 0.140, bar_h = 0.014,
  bar_percent = false,
  random_start = true,        -- a car you get into first has 33-100%
  refuel_control = 76,        -- INPUT_VEH_HANDBRAKE
  jerry_control = 51,         -- INPUT_CONTEXT
}

-- Tank sizes by vehicle class (no tank-volume read without memory access). nil = no fuel.
local TANK = {[0] = 45, 60, 75, 55, 65, 60, 60, 70, 15, 70, 150, 100, 75, nil, nil, nil, nil, 120, 70, 150, 200, nil}
local ELECTRIC = {voltic = true, surge = true, caddy = true, caddy2 = true, airtug = true, khamelion = true}
local electric_hashes = {}
for name in pairs(ELECTRIC) do electric_hashes[joaat(name)] = true end

-- Gas stations (settings_stations.ini of Simple Fuel).
local STATIONS = {
  {-64, -2530, 5}, {-67, -1760, 29}, {173, -1560, 28}, {-319, -1472, 30}, {1207, -1400, 35}, {267, -1261, 29},
  {-525, -1210, 18}, {821, -1029, 26}, {-720, -934, 18}, {1178, -328, 69}, {-2094, -318, 12}, {-1436, -275, 45},
  {623, 268, 102}, {2578, 361, 108}, {-1802, 802, 138}, {-2554, 2331, 32}, {2537, 2593, 37}, {263, 2604, 44},
  {1206, 2658, 37}, {1039, 2669, 39}, {52, 2783, 57}, {2677, 3265, 55}, {1780, 3327, 40}, {1691, 4926, 41},
  {2003, 3776, 32}, {-90, 6415, 31}, {1702, 6418, 32}, {177, 6602, 31},
}

local okshared, shared = pcall(require, "fuel_shared")
if not okshared or type(shared) ~= "table" then shared = {} end
shared.vehicles = shared.vehicles or {}   -- vehicle handle -> {level = 0..1, cap = litres, model = hash, empty = bool}
local vehicles = shared.vehicles
shared.settings = settings

--- helpers ---------------------------------------------------------------------------------------

local errors = {}
local function report(err)
  err = tostring(err)
  local t = game.time()
  if not errors[err] or t - errors[err] > 10000 then
    errors[err] = t
    log("error: " .. err)
  end
end
local function try(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then report(err) end
  return ok, err
end
local exists_cache = {}
local function has(name)
  local v = exists_cache[name]
  if v == nil then v = native.exists(name) and true or false exists_cache[name] = v end
  return v
end

local function me() return N.PLAYER_PED_ID() end
local function player() return N.PLAYER_ID() end
local function pos(e) return Nv.GET_ENTITY_COORDS(e, true) end
local function dist3(ax, ay, az, bx, by, bz) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2 + (az - bz) ^ 2) end

local function notify(text)
  N.BEGIN_TEXT_COMMAND_THEFEED_POST("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(text)
  return N.END_TEXT_COMMAND_THEFEED_POST_TICKER(false, false)
end
local function remove_note(h)
  if h and h ~= 0 and has("THEFEED_REMOVE_ITEM") then N.THEFEED_REMOVE_ITEM(h) end
  return 0
end
local notes = {refuel = 0, empty = 0, create = 0}
local function replace_note(which, text)
  notes[which] = remove_note(notes[which])
  notes[which] = notify(text)
end
local function help(text, beep)
  N.BEGIN_TEXT_COMMAND_DISPLAY_HELP("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(text)
  N.END_TEXT_COMMAND_DISPLAY_HELP(0, false, beep and true or false, -1)
end
local function control_pressed(c)
  return Nb.IS_CONTROL_PRESSED(2, c) or Nb.IS_DISABLED_CONTROL_PRESSED(2, c)
end
local function frame_time()
  local t = Nf.GET_FRAME_TIME()
  if t <= 0 or t > 0.5 then t = 1 / 30 end
  return t
end

local function my_menu_open() return Menu.IsOpen() end  -- (menu.lua keeps one stack per script)

local function touch_button(label, x, y, root)
  if Menu.IsOpen() then return end
  local w, h = 0.035, 0.055
  S.UI.DrawRect(x, y, w, h, 0, 0, 0, 150)
  S.UI.DrawText(label, x, y - 0.02, 0.5, 255, 255, 255, 230, 4, true)
  if mouse.pressed("left") then
    local mx, my = mouse.pos()
    if math.abs(mx - x) <= w / 2 and math.abs(my - y) <= h / 2 then
      Menu.Open(root)
    end
  end
end

--- per-vehicle fuel ------------------------------------------------------------------------------

-- The entry for a vehicle (created on first use), or nil if it has no fuel tank.
local function entry_for(veh)
  if veh == 0 or not Nb.DOES_ENTITY_EXIST(veh) then return nil end
  local model = N.GET_ENTITY_MODEL(veh)
  local e = vehicles[veh]
  if e and e.model == model then return e end
  local cap = TANK[N.GET_VEHICLE_CLASS(veh)]
  if not cap or electric_hashes[model] then
    vehicles[veh] = nil
    return nil
  end
  local level = 1.0
  if settings.random_start then level = 0.333 + math.random(0, 99) * 0.666 * 0.01 end
  e = {level = level, cap = cap, model = model, empty = false}
  vehicles[veh] = e
  return e
end

local function prune()
  for veh in pairs(vehicles) do
    if not Nb.DOES_ENTITY_EXIST(veh) then vehicles[veh] = nil end
  end
end

--- stations ------------------------------------------------------------------------------------

local stations = {}
for _, c in ipairs(STATIONS) do stations[#stations + 1] = {x = c[1] + 0.0, y = c[2] + 0.0, z = c[3] + 0.0} end
shared.stations = stations

local function blip_on(st)
  if st.blip and Nb.DOES_BLIP_EXIST(st.blip) then return end
  st.blip = N.ADD_BLIP_FOR_COORD(st.x, st.y, st.z)
  N.SET_BLIP_SPRITE(st.blip, settings.blip_sprite)
  N.SET_BLIP_AS_SHORT_RANGE(st.blip, true)
  N.BEGIN_TEXT_COMMAND_SET_BLIP_NAME("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME("Gas Station")
  N.END_TEXT_COMMAND_SET_BLIP_NAME(st.blip)
end
local function blip_off(st)
  if st.blip and Nb.DOES_BLIP_EXIST(st.blip) then N.REMOVE_BLIP(native.ref(st.blip)) end
  st.blip = nil
end
local function set_nearest(st, active, route)
  if active then blip_on(st) end
  if not st.blip then return end
  N.SET_BLIP_FLASHES(st.blip, active)
  N.SET_BLIP_ROUTE(st.blip, route and true or false)
  if route and has("SET_BLIP_ROUTE_COLOUR") then N.SET_BLIP_ROUTE_COLOUR(st.blip, 4) end
end

local function nearest_air(max, x, y, z)
  local best, bd = nil, max
  for i, st in ipairs(stations) do
    local d = dist3(x, y, z, st.x, st.y, st.z)
    if d < bd then best, bd = i, d end
  end
  return best, bd
end
local function nearest_path(max, x, y, z)
  local best, bd = nil, max
  for i, st in ipairs(stations) do
    local d = dist3(x, y, z, st.x, st.y, st.z)
    if d < max * 1.5 then
      local t = Nf.CALCULATE_TRAVEL_DISTANCE_BETWEEN_POINTS(x, y, z, st.x, st.y, st.z)
      if t > 0 and t < 100000 then d = t end
      if d < bd then best, bd = i, d end
    end
  end
  return best
end

--- money ---------------------------------------------------------------------------------------

local CHARACTERS = {[joaat("player_zero")] = 0, [joaat("player_one")] = 1, [joaat("player_two")] = 2}
local last_character = 0
local cash_to_pay = 0.0
local function cash_stat() return joaat("SP" .. last_character .. "_TOTAL_CASH") end
local function get_cash()
  local r = native.ref()
  N.STAT_GET_INT(cash_stat(), r, -1)
  return r:int()
end
local function add_cash(amount)
  N.STAT_SET_INT(cash_stat(), math.max(0, get_cash() + amount), true)
end
shared.get_cash = get_cash

--- state ---------------------------------------------------------------------------------------

local veh, cur = 0, nil            -- the vehicle the player is using, and its entry
local did_input, show_input_help, show_jerry_help = false, false, false
local below_crit, nearest = false, nil
local next_audio, next_dist = math.huge, 0
local ratio = 1.0
local jerry_veh = 0

local function consumption()
  if not cur or not Nb.IS_PLAYER_CONTROL_ON(player()) then return 0.0 end
  -- The original uses RPM x throttle from memory: estimate RPM from speed, throttle from input.
  local speed = Nf.GET_ENTITY_SPEED(veh)
  local vmax = Nf.GET_VEHICLE_ESTIMATED_MAX_SPEED(veh)
  if vmax < 5.0 then vmax = 50.0 end
  local rpm = 0.2 + 0.8 * math.min(1.0, speed / vmax)
  local throttle
  if N.GET_PED_IN_VEHICLE_SEAT(veh, -1) == me() then
    throttle = control_pressed(71) and 1.0 or (control_pressed(72) and speed > 1.0 and 0.5 or 0.0)
  else
    throttle = speed > 1.0 and 0.5 or 0.0  -- passenger: somebody else drives
  end
  local f = math.max(0.0, rpm * throttle)
  local c = 0.05 + 0.95 * math.sqrt(f)
  if below_crit then c = c * 0.666 end
  return c
end
shared.consumption = consumption

local function refuel(dt)
  N.SET_VEHICLE_UNDRIVEABLE(veh, false)
  cur.empty = false
  local liter
  if not settings.realistic or cur.level > 0.99 then
    notes.empty = remove_note(notes.empty)
    replace_note("refuel", "Refueled tank.")
    liter = (1.0 - cur.level) * cur.cap
    did_input = false
  else
    if notes.refuel == 0 then notes.refuel = notify("Refueling...") end
    liter = dt * settings.liter_per_second
  end
  cur.level = math.min(1.0, cur.level + liter / cur.cap)
  if settings.pay then
    cash_to_pay = cash_to_pay + liter * settings.gas_price
    local bucks = math.floor(cash_to_pay)
    if bucks > 0 then
      add_cash(-bucks)
      cash_to_pay = cash_to_pay - bucks
    end
  end
end

local function try_to_refuel(dt)
  if settings.realistic and Nf.GET_ENTITY_SPEED(veh) > settings.max_fill_speed then
    show_input_help, did_input = false, false
    notes.refuel = remove_note(notes.refuel)
    return
  end
  local mode = settings.input_mode
  local pressed = control_pressed(settings.refuel_control)
  if mode == "Hold" then
    show_input_help = cur.level < 0.99 and not pressed and not did_input
    if pressed or did_input then refuel(dt) else notes.refuel = remove_note(notes.refuel) end
  elseif mode == "Once" then
    if pressed then did_input = true end
    show_input_help = not did_input and cur.level < 0.99
    if did_input then refuel(dt) end
  else
    show_input_help = false
    if cur.level < 0.999 then refuel(dt) end
  end
end

-- Jerry can: the vehicle the player can refuel on foot, or 0.
local PETROLCAN = joaat("WEAPON_PETROLCAN")
local function jerry_target(strict)
  local pl = me()
  if Nb.IS_PED_IN_ANY_VEHICLE(pl, false) then return 0, "in a vehicle" end
  local r = native.ref()
  N.GET_CURRENT_PED_WEAPON(pl, r, true)
  if r:int() ~= PETROLCAN then return 0, "Equip the jerry can first." end
  if N.GET_AMMO_IN_PED_WEAPON(pl, PETROLCAN) < 1 then return 0, "The jerry can is empty." end
  local px, py, pz = pos(pl)
  local v = N.GET_CLOSEST_VEHICLE(px, py, pz, settings.max_jerry_dist, 0, 70)
  if v == 0 then
    -- GET_CLOSEST_VEHICLE skips some (mission/occupied) cars: try the last car the player used.
    local last = N.GET_VEHICLE_PED_IS_IN(pl, true)
    if last ~= 0 and Nb.DOES_ENTITY_EXIST(last) then
      local x, y, z = pos(last)
      if dist3(px, py, pz, x, y, z) <= settings.max_jerry_dist * 1.5 then v = last end
    end
  end
  if v == 0 then return 0, "No vehicle close enough." end
  local e = entry_for(v)
  if not e then return 0, "This vehicle has no fuel tank." end
  if e.level > 0.99 then return 0, "The tank is full." end
  if strict then
    local vx, vy = pos(v)
    local fx, fy = Nv.GET_ENTITY_FORWARD_VECTOR(pl)
    local cx, cy = vx - px, vy - py
    local l1, l2 = math.sqrt(cx * cx + cy * cy), math.sqrt(fx * fx + fy * fy)
    if l1 < 0.01 or l2 < 0.01 or (cx * fx + cy * fy) / (l1 * l2) < 0.6 then return 0, "Face the vehicle." end
  end
  return v
end

local JERRY_DICT = "weapon@w_sp_jerrycan"
local function play(anim) N.TASK_PLAY_ANIM(me(), JERRY_DICT, anim, 8.0, 0.0, -1, 16, 0.0, false, false, false) end
local function sleep(ms) local t = game.time() + ms while game.time() < t do wait(0) end end

-- hold = true: while the context control is held (the original); false: until full or empty (menu).
local function refuel_with_jerry_can(v, hold)
  if Menu.IsOpen() then Menu.Close() end
  local e = entry_for(v)
  if not e then return end
  local pl = me()
  N.REQUEST_ANIM_DICT(JERRY_DICT)
  local t0 = game.time()
  while not Nb.HAS_ANIM_DICT_LOADED(JERRY_DICT) do
    if game.time() - t0 > 2000 then
      S.UI.ShowSubtitle("Didn't load " .. JERRY_DICT .. ". Time out.", 1000)
      return
    end
    wait(0)
  end
  local function still() return (not hold or control_pressed(settings.jerry_control)) and Nb.DOES_ENTITY_EXIST(v) end
  play("fire_intro")
  sleep(833)
  local ammo = N.GET_AMMO_IN_PED_WEAPON(pl, PETROLCAN)
  replace_note("refuel", "Refueling...")
  local liters = e.level * e.cap
  while still() and liters < e.cap and ammo > 0 do
    play("fire")
    for _ = 1, 8 do
      if ammo > 0 and still() and liters < e.cap then
        local add = 0.125 * settings.liter_per_second * 0.3
        ammo = math.max(0, ammo - math.floor(4500.0 * add / settings.jerry_capacity))
        N.SET_PED_AMMO(pl, PETROLCAN, ammo)
        liters = liters + add
        e.level = math.min(1.0, liters / e.cap)
      else
        break
      end
      sleep(120)
    end
  end
  notes.refuel = remove_note(notes.refuel)
  if liters >= e.cap then
    e.level = 1.0
    notes.refuel = notify("Refueled tank.")
  end
  if e.level > 0 then
    e.empty = false
    N.SET_VEHICLE_UNDRIVEABLE(v, false)
  end
  play("fire_outro")
  sleep(1033)
  show_jerry_help = false
end

--- HUD -----------------------------------------------------------------------------------------

local BAR_NORM, BAR_CRIT = {200, 100, 10}, {230, 20, 20}
local function bar_rect(x, y, w, h, r, g, b, a)
  N.DRAW_RECT(x + 0.5 * w * ratio, y, w * ratio, h, r, g, b, a)
end
local function draw_bar(level)
  local s = settings
  bar_rect(s.bar_x, s.bar_y, s.bar_w, s.bar_h, 0, 0, 0, 120)
  local c = below_crit and BAR_CRIT or BAR_NORM
  bar_rect(s.bar_x, s.bar_y, s.bar_w * level, s.bar_h * 0.6, c[1], c[2], c[3], 255)
  if s.bar_percent then
    S.UI.DrawText(string.format("%d%%", math.floor(level * 100 + 0.5)), s.bar_x + s.bar_w * ratio + 0.004,
      s.bar_y - 0.012, 0.25, 255, 255, 255, 220, 0)
  end
end

--- update (the original's update / updateRare) -------------------------------------------------

local function blips_visible()
  if settings.blips == "On" then return true end
  if settings.blips == "Auto" then return cur ~= nil end
  return false
end
local function refresh_blips()
  local vis = blips_visible()
  for i, st in ipairs(stations) do
    if i ~= nearest then
      if vis then blip_on(st) else blip_off(st) end
    end
  end
end
local function drop_nearest()
  if nearest and stations[nearest] then
    set_nearest(stations[nearest], false, false)
    if not blips_visible() then blip_off(stations[nearest]) end
  end
  nearest = nil
end

local function update_rare(now)
  if not cur then
    below_crit = false
    drop_nearest()
  else
    local running = Nb.GET_IS_VEHICLE_ENGINE_RUNNING(veh)
    if below_crit then
      if cur.level > settings.critical then
        below_crit = false
        drop_nearest()
      else
        if running and settings.low_audio and now > next_audio then
          N.PLAY_SOUND_FRONTEND(-1, "Virus_Eradicated", "LESTER1A_SOUNDS", true)
          next_audio = settings.low_audio_interval > 0 and now + settings.low_audio_interval * 1000 or math.huge
        end
        if now > next_dist then
          next_dist = now + settings.dist_calc_ms
          local x, y, z = pos(me())
          local n = nearest_path(5000, x, y, z)
          if n ~= nearest then
            drop_nearest()
            nearest = n
            if n then set_nearest(stations[n], true, settings.route) end
          end
        end
      end
    elseif cur.level <= settings.critical then
      below_crit = true
      if running and settings.low_audio then
        N.PLAY_SOUND_FRONTEND(-1, "Virus_Eradicated", "LESTER1A_SOUNDS", true)
        next_audio = now + 200
      end
      if running and settings.low_note then replace_note("empty", "Your fuel level is low!") end
      if now > next_dist then
        next_dist = now + settings.dist_calc_ms
        local x, y, z = pos(me())
        nearest = nearest_path(5000, x, y, z)
        if nearest then set_nearest(stations[nearest], true, settings.route) end
      end
    else
      drop_nearest()
    end
  end
  if has("GET_ASPECT_RATIO") then
    local a = Nf.GET_ASPECT_RATIO(false)
    if a > 0.5 then ratio = 16.0 / 9.0 / a end
  end
  local j = jerry_target(true)
  show_jerry_help = j ~= 0
  jerry_veh = j
  local m = N.GET_ENTITY_MODEL(me())
  if CHARACTERS[m] then last_character = CHARACTERS[m] end
  if settings.blips == "Auto" then refresh_blips() end
  prune()
end

local function update(now)
  local pl = me()
  if not Nb.DOES_ENTITY_EXIST(pl) then return end
  local v = N.GET_VEHICLE_PED_IS_USING(pl)
  if v ~= veh then
    veh = v
    cur = entry_for(v)
    did_input, show_input_help = false, false
    notes.refuel = remove_note(notes.refuel)
    notes.empty = remove_note(notes.empty)
    if settings.blips == "Auto" then refresh_blips() end
  elseif cur and (not Nb.DOES_ENTITY_EXIST(veh) or vehicles[veh] ~= cur) then
    cur = entry_for(veh)
  end
  shared.current = cur and veh or 0
  if cur then
    local dt = frame_time()
    local before = cur.level
    local x, y, z = pos(pl)
    if nearest_air(settings.max_fill_dist, x, y, z) then
      try_to_refuel(dt)
    else
      show_input_help = false
      notes.refuel = remove_note(notes.refuel)
    end
    local refuelling = cur.level > before
    if not refuelling and cur.level > 0.0 and Nb.GET_IS_VEHICLE_ENGINE_RUNNING(veh) then
      cur.level = cur.level - dt * consumption() / (60.0 * settings.fuel_time)
      if cur.level < 0.01 then
        cur.level = 0.0
        replace_note("empty", "You ran out of fuel.")
      end
    end
    if cur.level <= 0.0 then
      -- Empty: the engine dies and won't start again until refuelled.
      if not cur.empty then
        cur.empty = true
        N.SET_VEHICLE_UNDRIVEABLE(veh, true)
      end
      if Nb.GET_IS_VEHICLE_ENGINE_RUNNING(veh) then N.SET_VEHICLE_ENGINE_ON(veh, false, true) end
    end
    if settings.bar and Nb.IS_PLAYER_CONTROL_ON(player()) and not my_menu_open() then draw_bar(cur.level) end
  else
    show_input_help = false
    if show_jerry_help and jerry_veh ~= 0 and control_pressed(settings.jerry_control) then
      refuel_with_jerry_can(jerry_veh, true)
    end
  end
  if not Menu.IsOpen() then
    if show_jerry_help then help("Hold ~INPUT_CONTEXT~ to refuel with jerry can.", true)
    elseif show_input_help then help("Press ~INPUT_VEH_HANDBRAKE~ to refuel.", false) end
  end
end

--- mod on/off, stations menu ---------------------------------------------------------------------

local function enable_mod(on)
  settings.enabled = on
  if not on then
    drop_nearest()
    for _, st in ipairs(stations) do blip_off(st) end
    for v, e in pairs(vehicles) do
      if e.empty and Nb.DOES_ENTITY_EXIST(v) then N.SET_VEHICLE_UNDRIVEABLE(v, false) end
    end
    show_input_help, show_jerry_help = false, false
  else
    refresh_blips()
  end
end

local function create_station()
  local x, y, z = pos(me())
  if nearest_air(30.0, x, y, z) then
    replace_note("create", "Here already exists a gas station!")
    return false
  end
  local st = {x = x, y = y, z = z, custom = true}
  stations[#stations + 1] = st
  if settings.blips ~= "Off" then blip_on(st) end
  replace_note("create", "Gas station created (this session).")
  return true
end
local function remove_station()
  local x, y, z = pos(me())
  local n = nearest_air(30.0, x, y, z)
  if not n then
    replace_note("create", "No gas station found.")
    return false
  end
  if nearest == n then drop_nearest() end
  blip_off(stations[n])
  table.remove(stations, n)
  if nearest and nearest > n then nearest = nearest - 1 end
  replace_note("create", "Nearest gas station removed.")
  return true
end

--- menu --------------------------------------------------------------------------------------

local function index_of(t, v)
  for i, x in ipairs(t) do if x == v then return i end end
  return 1
end
local function setting_list(m, label, key, values, fn)
  return m:List(label, values, index_of(values, settings[key]), function(v) settings[key] = v if fn then fn(v) end end)
end
local function setting_toggle(m, label, key, fn)
  return m:Toggle(label, settings[key], function(on) settings[key] = on if fn then fn(on) end end)
end
local function steps(from, to, step)
  local t = {}
  local n = math.floor((to - from) / step + 0.5)
  for i = 0, n do t[#t + 1] = math.floor((from + i * step) * 1000 + 0.5) / 1000 end
  return t
end

local main = Menu.new("Simple Fuel", "FUEL")
local enabled_item = main:Toggle("Mod enabled", settings.enabled, function(on) enable_mod(on) end)
main:Action("Refuel here", function()
  if not cur then S.UI.Notify("Get in a vehicle with a fuel tank first.") return end
  local x, y, z = pos(me())
  if not nearest_air(settings.max_fill_dist, x, y, z) then S.UI.Notify("No gas station nearby.") return end
  if settings.realistic and Nf.GET_ENTITY_SPEED(veh) > settings.max_fill_speed then S.UI.Notify("Stop the vehicle first.") return end
  did_input = true  -- as one press of the refuel control, in every input mode
end)
main:Action("Refuel with jerry can", function()
  local v, why = jerry_target(false)
  if v == 0 then S.UI.Notify(why or "Can't refuel here.") return end
  refuel_with_jerry_can(v, false)
end)
setting_list(main, "Fuel time (min)", "fuel_time", {0.5, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0, 15.0, 20.0})

local rm = Menu.new("Simple Fuel", "REFUELING")
setting_toggle(rm, "Realistic", "realistic")
setting_list(rm, "Input", "input_mode", {"Auto", "Once", "Hold"})
main:Submenu("Refueling", rm)

local nm = Menu.new("Simple Fuel", "NAVIGATION")
setting_toggle(nm, "Shortest route", "route", function(on)
  if nearest then set_nearest(stations[nearest], true, on) end
end)
setting_list(nm, "Blips visible", "blips", {"Off", "On", "Auto"}, function() refresh_blips() end)
setting_list(nm, "Route update (ms)", "dist_calc_ms", {1000, 2000, 5000, 10000, 20000, 60000})
main:Submenu("Navigation", nm)

local mm = Menu.new("Simple Fuel", "MONEY")
setting_toggle(mm, "Pay for fuel", "pay")
setting_list(mm, "Gas price ($/l)", "gas_price", steps(0.1, 5.0, 0.1))
main:Submenu("Money", mm)

local lm = Menu.new("Simple Fuel", "LOW FUEL")
setting_toggle(lm, "Notification", "low_note")
setting_toggle(lm, "Audio reminder", "low_audio")
setting_list(lm, "Audio interval (s)", "low_audio_interval", {0, 5, 10, 15, 20, 30, 45, 60})
main:Submenu("Low fuel", lm)

local bm = Menu.new("Simple Fuel", "FUEL BAR")
setting_toggle(bm, "Visible", "bar")
setting_toggle(bm, "Show percent", "bar_percent")
setting_list(bm, "X position", "bar_x", steps(0.0, 0.9, 0.002))
setting_list(bm, "Y position", "bar_y", steps(0.02, 0.998, 0.002))
setting_list(bm, "Width", "bar_w", steps(0.02, 0.5, 0.01))
setting_list(bm, "Height", "bar_h", steps(0.004, 0.05, 0.002))
main:Submenu("Fuel bar", bm)

local sm = Menu.new("Simple Fuel", "STATIONS")
sm:Action("Create station here", create_station)
sm:Action("Remove closest station", remove_station)
main:Submenu("Stations", sm)
setting_toggle(main, "Touch button (F)", "touch_button")

shared.menus = {main = main, refuel = rm, navigation = nm, money = mm, low = lm, bar = bm, stations = sm}

--- main loop --------------------------------------------------------------------------------

local run_count = 0
enable_mod(settings.enabled)

function tick()
  local now = game.time()
  if settings.enabled then
    try(update, now)
    run_count = run_count + 1
    if run_count >= 20 then
      run_count = 0
      try(update_rare, now)
    end
    if cur and my_menu_open() then
      S.UI.DrawText(string.format("Fuel %d%%  -  consumption %d%%", math.floor(cur.level * 100 + 0.5),
        math.floor(100 * consumption())), 0.5, 0.93, 0.35, 255, 255, 255, 230, 0, true, true)
    end
  end
  enabled_item.value = settings.enabled
  if settings.touch_button then try(touch_button, "F", settings.touch_x, settings.touch_y, main) end
  try(Menu.Update, settings.menu_key, main)
end

shared.create_station = create_station
shared.remove_station = remove_station
shared.entry_for = entry_for

log("Simple Fuel loaded: " .. settings.menu_key .. " opens the menu")
