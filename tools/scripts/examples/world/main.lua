-- World Control: an original example mod in the spirit of the popular PC weather and world
-- scripts.
--
-- F8 opens the menu (change it in `config` below; it is also in the controller's Mods menu):
--   Weather       any of the game's weather types, changed at once or blended over 15 s; "Game"
--                 gives it back to the game
--   Time          set the hour; freeze it; run it faster; or sync it to this computer's clock
--   Traffic       vehicle, parked car and pedestrian density, from none to normal
--   Blackout      the city's lights go out
--   Riots         everyone fights everyone
--   Wind, gravity, sea   (the sea from flat calm to huge swells)
--   Scenes        one pick sets the lot: stormy night, snowy morning, ghost town, rush hour,
--                 blackout chaos, golden hour, foggy dawn
--   Changing weather   the weather moves on by itself every few minutes, the way real weather
--                 does (clear, clouds, overcast, rain, thunder, clearing, ...)
--   Lightning     a strike now
-- Every setting is remembered and applied again at the next start. Turning the mod off (Mods
-- page) gives the game its weather, clock, lights and gravity back.

local Menu = require("menu")
local W = require("world_shared")

local config = {menu_key = "F8"}
local WEATHERS = {"Game", "EXTRASUNNY", "CLEAR", "CLOUDS", "SMOG", "FOGGY", "OVERCAST", "RAIN", "THUNDER", "CLEARING",
  "NEUTRAL", "SNOW", "BLIZZARD", "SNOWLIGHT"}
local WEATHER_NAMES = {"Game's own", "Extra sunny", "Clear", "Clouds", "Smog", "Foggy", "Overcast", "Rain", "Thunder",
  "Clearing", "Neutral", "Snow", "Blizzard", "Light snow"}
local DENSITIES = {0.0, 0.25, 0.5, 0.75, 1.0}
local DENSITY_NAMES = {"None", "25%", "50%", "75%", "Normal"}
local TIME_MODES = {"Game", "Frozen", "Fast (x4)", "Very fast (x15)", "This computer's clock"}
local GRAVITY_NAMES = {"Normal", "Low", "Very low", "None"}
local WIND_NAMES = {"Game", "Calm", "Breeze", "Windy", "Storm"}
local WIND_SPEEDS = {nil, 0.0, 3.0, 8.0, 12.0}
local SEA_NAMES = {"Game", "Flat calm", "Calm", "Rough", "Huge swells"}
local SEA_SCALES = {nil, 0.0, 0.5, 2.0, 4.0}
local CYCLE_NAMES = {"Off", "Every 3 minutes", "Every 8 minutes", "Every 20 minutes"}
local CYCLE_MINUTES = {nil, 3, 8, 20}
-- What each weather may turn into (indexes into WEATHERS), the way the sky moves on.
local NEXT = {
  EXTRASUNNY = {"EXTRASUNNY", "CLEAR"}, CLEAR = {"EXTRASUNNY", "CLOUDS", "SMOG"}, CLOUDS = {"CLEAR", "OVERCAST", "SMOG"},
  SMOG = {"CLEAR", "CLOUDS", "FOGGY"}, FOGGY = {"SMOG", "CLOUDS"}, OVERCAST = {"CLOUDS", "RAIN"},
  RAIN = {"THUNDER", "CLEARING", "OVERCAST"}, THUNDER = {"RAIN", "CLEARING"}, CLEARING = {"CLEAR", "CLOUDS"},
  NEUTRAL = {"CLEAR"}, SNOW = {"SNOWLIGHT", "BLIZZARD"}, BLIZZARD = {"SNOW"}, SNOWLIGHT = {"SNOW", "CLEAR"},
}
-- Scenes: {name, weather, hour, traffic, parked, peds, blackout, riots, wind, sea}.
local SCENES = {
  {"Stormy night", "THUNDER", 23, 3, 5, 2, false, false, 5, 4},
  {"Snowy morning", "SNOW", 8, 3, 5, 3, false, false, 3, 1},
  {"Ghost town", "FOGGY", 6, 1, 1, 1, false, false, 2, 3},
  {"Rush hour", "CLEAR", 8, 5, 5, 5, false, false, 1, 1},
  {"Blackout chaos", "THUNDER", 2, 4, 5, 5, true, true, 4, 4},
  {"Golden hour", "EXTRASUNNY", 19, 4, 5, 4, false, false, 3, 3},
  {"Foggy dawn", "FOGGY", 5, 2, 5, 2, false, false, 2, 2},
}

local s = {
  weather = storage.get("weather", 1), blend = storage.get("blend", true), time_mode = storage.get("time_mode", 1),
  hour = storage.get("hour", -1), traffic = storage.get("traffic", 5), parked = storage.get("parked", 5),
  peds = storage.get("peds", 5), blackout = storage.get("blackout", false), riots = storage.get("riots", false),
  wind = storage.get("wind", 1), gravity = storage.get("gravity", 1), sea = storage.get("sea", 1),
  cycle = storage.get("cycle", 1),
}
W.settings, W.config, W.WEATHERS, W.SCENES, W.NEXT, W.SEA_SCALES = s, config, WEATHERS, SCENES, NEXT, SEA_SCALES
local function weather_index(name) for i, w in ipairs(WEATHERS) do if w == name then return i end end return 1 end
W.weather_index = weather_index
local frozen_at = nil   -- {h, m, s} while the clock is frozen
local fast_carry = 0.0

local function set(key, value) s[key] = value storage.set(key, value) end

--- applying -------------------------------------------------------------------------------------

local function apply_weather(instant)
  if s.weather == 1 then
    N.CLEAR_OVERRIDE_WEATHER()
    N.CLEAR_WEATHER_TYPE_PERSIST()
    return
  end
  local w = WEATHERS[s.weather]
  if s.blend and not instant then
    N.SET_WEATHER_TYPE_OVERTIME_PERSIST(w, 15.0)
  else
    N.SET_WEATHER_TYPE_NOW_PERSIST(w)
    N.SET_WEATHER_TYPE_NOW(w)
  end
  N.SET_OVERRIDE_WEATHER(w)
end
local function apply_world()
  N.SET_ARTIFICIAL_LIGHTS_STATE(s.blackout)
  N.SET_RIOT_MODE_ENABLED(s.riots)
  N.SET_GRAVITY_LEVEL(s.gravity - 1)
  if WIND_SPEEDS[s.wind] then N.SET_WIND_SPEED(WIND_SPEEDS[s.wind]) end
  N.SET_DEEP_OCEAN_SCALER(SEA_SCALES[s.sea] or 1.0)
end
local function local_time()
  local y, mo, d, h, mi, se = native.ref(), native.ref(), native.ref(), native.ref(), native.ref(), native.ref()
  N.GET_LOCAL_TIME(y, mo, d, h, mi, se)
  return h:int(), mi:int(), se:int()
end
W.local_time = local_time

local function set_time_mode(i)
  set("time_mode", i)
  frozen_at = nil
  N.PAUSE_CLOCK(false)
  if i == 2 then frozen_at = {N.GET_CLOCK_HOURS(), N.GET_CLOCK_MINUTES(), 0} N.PAUSE_CLOCK(true) end
end
W.set_time_mode = set_time_mode
local function set_hour(h)
  set("hour", h)
  N.SET_CLOCK_TIME(h, 0, 0)
  if frozen_at then frozen_at = {h, 0, 0} end
end
W.set_hour = set_hour

--- menu -------------------------------------------------------------------------------------------

local main = Menu.new("World Control", "WEATHER, TIME, TRAFFIC")
local items = {}
items.weather = main:List("Weather", WEATHER_NAMES, s.weather, function(_, i) set("weather", i) apply_weather(false) end)
main:Toggle("Blend into new weather (15 s)", s.blend, function(v) set("blend", v) end)
local hours = {}
for h = 0, 23 do hours[#hours + 1] = string.format("%02d:00", h) end
main:List("Set the time", hours, math.max(1, s.hour + 1), function(_, i) set_hour(i - 1) end)
items.time_mode = main:List("Clock", TIME_MODES, s.time_mode, function(_, i) set_time_mode(i) end)
items.traffic = main:List("Traffic", DENSITY_NAMES, s.traffic, function(_, i) set("traffic", i) end)
items.parked = main:List("Parked cars", DENSITY_NAMES, s.parked, function(_, i) set("parked", i) end)
items.peds = main:List("Pedestrians", DENSITY_NAMES, s.peds, function(_, i) set("peds", i) end)
items.blackout = main:Toggle("Blackout", s.blackout, function(v) set("blackout", v) apply_world() end)
items.riots = main:Toggle("Riots", s.riots, function(v) set("riots", v) apply_world() end)
items.wind = main:List("Wind", WIND_NAMES, s.wind, function(_, i) set("wind", i) apply_world() end)
items.gravity = main:List("Gravity", GRAVITY_NAMES, s.gravity, function(_, i) set("gravity", i) apply_world() end)
items.sea = main:List("Sea", SEA_NAMES, s.sea, function(_, i) set("sea", i) apply_world() end)
local cycle_at = 0
items.cycle = main:List("Changing weather", CYCLE_NAMES, s.cycle, function(_, i) set("cycle", i) cycle_at = 0 end)
main:Action("Lightning", function() N.FORCE_LIGHTNING_FLASH() end)
-- The weather moves on: one of the next kinds for the one now (the game's own when none is set).
local function next_weather()
  local now = WEATHERS[s.weather]
  if s.weather == 1 then now = "CLEAR" end
  local choices = NEXT[now] or {"CLEAR"}
  local pick = choices[math.random(#choices)]
  set("weather", weather_index(pick))
  items.weather.index = s.weather
  apply_weather(false)
  return pick
end
W.next_weather = next_weather
local DEFAULTS = {weather = 1, time_mode = 1, traffic = 5, parked = 5, peds = 5, blackout = false, riots = false,
  wind = 1, gravity = 1, sea = 1, cycle = 1}
local function reset()
  for k, v in pairs(DEFAULTS) do
    set(k, v)
    if type(v) == "boolean" then items[k].value = v else items[k].index = v end
  end
  set_time_mode(1)
  apply_weather(true)
  apply_world()
end
W.reset = reset
local function scene(sc)
  local keys = {"traffic", "parked", "peds", "blackout", "riots", "wind", "sea"}
  set("weather", weather_index(sc[2]))
  items.weather.index = s.weather
  for k, key in ipairs(keys) do
    set(key, sc[k + 3])
    if type(sc[k + 3]) == "boolean" then items[key].value = sc[k + 3] else items[key].index = sc[k + 3] end
  end
  set("cycle", 1)
  items.cycle.index = 1
  if s.time_mode == 5 then set_time_mode(1) items.time_mode.index = 1 end  -- (a scene picks its hour)
  set_hour(sc[3])
  apply_weather(false)
  apply_world()
  return true
end
W.scene = scene
local scenes = Menu.new("Scenes", "ONE PICK SETS THE LOT")
for _, sc in ipairs(SCENES) do scenes:Action(sc[1], function() scene(sc) end) end
main:Submenu("Scenes", scenes)
main:Action("Everything back to the game's", reset)
W.menus = {main = main}

--- every frame ------------------------------------------------------------------------------------

local function update()
  -- Density has to be set every frame.
  local t, p, pk = DENSITIES[s.traffic], DENSITIES[s.peds], DENSITIES[s.parked]
  if t < 1.0 then
    N.SET_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME(t)
    N.SET_RANDOM_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME(t)
  end
  if pk < 1.0 then N.SET_PARKED_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME(pk) end
  if p < 1.0 then
    N.SET_PED_DENSITY_MULTIPLIER_THIS_FRAME(p)
    N.SET_SCENARIO_PED_DENSITY_MULTIPLIER_THIS_FRAME(p, p)
  end
  -- The clock.
  if s.time_mode == 2 and frozen_at then
    N.SET_CLOCK_TIME(frozen_at[1], frozen_at[2], frozen_at[3])  -- (missions unpause it)
  elseif s.time_mode == 3 or s.time_mode == 4 then
    -- The game's minute is 2 real seconds; add the extra minutes.
    fast_carry = fast_carry + Nf.GET_FRAME_TIME() * (s.time_mode == 3 and 3 or 14) / 2.0
    if fast_carry >= 1.0 then
      local m = math.floor(fast_carry)
      fast_carry = fast_carry - m
      N.ADD_TO_CLOCK_TIME(0, m, 0)
    end
  elseif s.time_mode == 5 then
    N.SET_CLOCK_TIME(local_time())
  end
  -- Changing weather.
  local every = CYCLE_MINUTES[s.cycle]
  if every then
    local now = game.time()
    if cycle_at == 0 then cycle_at = now + every * 60000
    elseif now >= cycle_at then cycle_at = now + every * 60000 next_weather() end
  end
end

function on_stop()
  N.PAUSE_CLOCK(false)
  N.CLEAR_OVERRIDE_WEATHER()
  N.CLEAR_WEATHER_TYPE_PERSIST()
  N.SET_ARTIFICIAL_LIGHTS_STATE(false)
  N.SET_RIOT_MODE_ENABLED(false)
  N.SET_GRAVITY_LEVEL(0)
  N.SET_DEEP_OCEAN_SCALER(1.0)
end

-- Saved settings, applied once the game has loaded.
while Nb.IS_PLAYER_SWITCH_IN_PROGRESS() or not Nb.IS_SCREEN_FADED_IN() do wait(500) end
if s.weather ~= 1 then apply_weather(true) end
if s.time_mode == 2 then set_time_mode(2) end
apply_world()

function tick()
  local ok, err = pcall(update)
  if not ok then log("update failed: " .. tostring(err)) end
  Menu.Update(config.menu_key, main)
end

log("World Control loaded: " .. config.menu_key .. " opens the menu")
