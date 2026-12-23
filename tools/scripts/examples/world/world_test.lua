-- world_test.lua: checks World Control: weather, set time, frozen, fast and synced clock, and
-- putting everything back. Needs --gtav_scripts_test=true.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)

local W = require("world_shared")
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
local function item(label)
  for _, it in ipairs(W.menus.main.items) do if it.label == label then return it end end
end
local function pick(label, i) local it = item(label) it.index = i it.fn(it.values[i], i) end
local function clock() return N.GET_CLOCK_HOURS() * 60 + N.GET_CLOCK_MINUTES() end

wait(3000)
check("world control is running", W.menus ~= nil)
if not W.menus then log("world test done: 1 failure(s)") return end
local used = {"SET_DEEP_OCEAN_SCALER", "GET_DEEP_OCEAN_SCALER", "FORCE_LIGHTNING_FLASH", "SET_WEATHER_TYPE_NOW_PERSIST", "SET_WEATHER_TYPE_OVERTIME_PERSIST", "CLEAR_WEATHER_TYPE_PERSIST",
  "SET_OVERRIDE_WEATHER", "CLEAR_OVERRIDE_WEATHER", "PAUSE_CLOCK", "ADD_TO_CLOCK_TIME", "GET_LOCAL_TIME",
  "SET_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME", "SET_PED_DENSITY_MULTIPLIER_THIS_FRAME",
  "SET_PARKED_VEHICLE_DENSITY_MULTIPLIER_THIS_FRAME", "SET_SCENARIO_PED_DENSITY_MULTIPLIER_THIS_FRAME",
  "SET_ARTIFICIAL_LIGHTS_STATE", "SET_RIOT_MODE_ENABLED", "SET_GRAVITY_LEVEL", "SET_WIND_SPEED"}
local missing = {}
for _, n in ipairs(used) do if not native.exists(n) then missing[#missing + 1] = n end end
check("every command World Control uses exists", #missing == 0, table.concat(missing, " "))

-- Weather, at once.
W.settings.blend = false
pick("Weather", 8)  -- Rain
wait(1000)
local now_w = N.GET_PREV_WEATHER_TYPE_HASH_NAME() & 0xFFFFFFFF
check("rain from the menu", now_w == (joaat("RAIN") & 0xFFFFFFFF), string.format("%08X", now_w))
pick("Weather", 2)  -- Extra sunny
wait(1000)
now_w = N.GET_PREV_WEATHER_TYPE_HASH_NAME() & 0xFFFFFFFF
check("extra sunny from the menu", now_w == (joaat("EXTRASUNNY") & 0xFFFFFFFF), string.format("%08X", now_w))

-- Time.
W.set_hour(3)
check("set the time to 03:00", N.GET_CLOCK_HOURS() == 3, N.GET_CLOCK_HOURS())
pick("Clock", 2)  -- frozen
local t1 = clock()
wait(6000)
check("a frozen clock stays put", clock() == t1, t1 .. " -> " .. clock())
pick("Clock", 4)  -- x15
t1 = clock()
wait(4000)
local gained = (clock() - t1) % 1440
check("the very fast clock runs ahead", gained >= 20, gained .. " game minutes in 4 s")
pick("Clock", 5)  -- this computer's clock
wait(500)
local h, m = W.local_time()
check("synced to this computer's clock", N.GET_CLOCK_HOURS() == h and math.abs(N.GET_CLOCK_MINUTES() - m) <= 1,
  string.format("%02d:%02d vs %02d:%02d", N.GET_CLOCK_HOURS(), N.GET_CLOCK_MINUTES(), h, m))

-- The world switches run without errors (no getters to read them back).
pick("Traffic", 1)
pick("Pedestrians", 1)
item("Blackout").fn(true)
item("Riots").fn(true)
pick("Wind", 5)
pick("Gravity", 2)
wait(3000)
check("density, blackout, riots, wind and gravity run", W.settings.traffic == 1 and W.settings.blackout)

-- The sea.
pick("Sea", 5)
wait(300)
check("huge swells", math.abs(Nf.GET_DEEP_OCEAN_SCALER() - 4.0) < 0.01, Nf.GET_DEEP_OCEAN_SCALER())
pick("Sea", 2)
wait(300)
check("flat calm", Nf.GET_DEEP_OCEAN_SCALER() < 0.01, Nf.GET_DEEP_OCEAN_SCALER())
-- Changing weather: each step is one the sky can move on to.
W.settings.weather = W.weather_index("RAIN")
local ok, seen = true, {}
for _ = 1, 6 do
  local before = W.WEATHERS[W.settings.weather]
  local after = W.next_weather()
  local allowed = false
  for _, n in ipairs(W.NEXT[before]) do if n == after then allowed = true end end
  ok = ok and allowed
  seen[#seen + 1] = after
end
check("the weather moves on naturally", ok, table.concat(seen, " "))
pick("Changing weather", 2)
check("changing weather on", W.settings.cycle == 2)
-- Lightning runs.
check("lightning", pcall(item("Lightning").fn))
-- Scenes: every weather in them is real; a scene sets everything.
local bad = {}
for _, sc in ipairs(W.SCENES) do if W.weather_index(sc[2]) == 1 then bad[#bad + 1] = sc[2] end end
check("every scene's weather exists", #bad == 0, table.concat(bad, " "))
W.scene(W.SCENES[5])  -- (blackout chaos)
wait(500)
check("a scene sets the lot", W.WEATHERS[W.settings.weather] == "THUNDER" and N.GET_CLOCK_HOURS() == 2
  and W.settings.blackout and W.settings.riots and W.settings.sea == 4 and W.settings.cycle == 1,
  string.format("%s %d %s", W.WEATHERS[W.settings.weather], N.GET_CLOCK_HOURS(), tostring(W.settings.blackout)))
W.scene(W.SCENES[3])  -- (ghost town)
check("ghost town: no traffic or people", W.settings.traffic == 1 and W.settings.peds == 1 and not W.settings.riots)

W.reset()
pick("Clock", 1)
wait(1000)
local t2 = clock()
wait(4500)
check("back to the game's clock: it runs at its own pace", (clock() - t2) % 1440 >= 1 and (clock() - t2) % 1440 <= 4,
  (clock() - t2) % 1440)
check("everything back to the game's", W.settings.weather == 1 and W.settings.traffic == 5 and not W.settings.riots
  and W.settings.gravity == 1 and W.settings.sea == 1 and W.settings.cycle == 1)
log("world test done: " .. failures .. " failure(s)")
