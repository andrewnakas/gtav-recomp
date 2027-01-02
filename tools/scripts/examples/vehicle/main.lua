-- Vehicle Controls: the things a driver does besides driving, an original example mod.
--
-- 0 opens the menu (keyboard, mouse, touch; on a controller it is in the Mods menu, RB + D-pad Right).
-- Hotkeys (change them in `config` below):
--   Numpad 1 / 3   left / right indicator (turns itself off after the turn), Numpad 2 hazards
--   Numpad 0       seatbelt: buckled, you stay in the seat in a crash; unbuckled you can go through
--                  the windscreen, and a chime reminds you when you drive off
--   Numpad .       engine off / on (it stays off until you turn it on again)
--   Numpad +       cruise control: holds the speed you set it at; braking or a crash cancels it
-- The menu also has doors, hood, trunk, windows, the interior light, headlights, high beams,
-- the convertible roof and the radio. Seatbelt and chime settings are remembered (storage).

local Menu = require("menu")
local V = require("vehicle_shared")

local config = {
  menu_key = "0",
  left_key = "Keypad 1", hazard_key = "Keypad 2", right_key = "Keypad 3",
  belt_key = "Keypad 0", engine_key = "Keypad .", cruise_key = "Keypad +",
  turn_cancel_degrees = 70,  -- an indicator turns off after the car has turned this far
}

local INPUT_ACCELERATE, INPUT_BRAKE = 71, 72
local FLAG_FLY_THROUGH_WINDSCREEN = 32

--- helpers ----------------------------------------------------------------------------------------

local function me() return N.PLAYER_PED_ID() end
local function notify(text)
  N.BEGIN_TEXT_COMMAND_THEFEED_POST("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(text)
  N.END_TEXT_COMMAND_THEFEED_POST_TICKER(false, false)
end
local function beep(name) N.PLAY_SOUND_FRONTEND(-1, name or "NAV_UP_DOWN", "HUD_FRONTEND_DEFAULT_SOUNDSET", true) end
local function vehicle()
  local p = me()
  if not Nb.IS_PED_IN_ANY_VEHICLE(p, false) then return nil end
  return N.GET_VEHICLE_PED_IS_IN(p, false)
end
local function driving()
  local v = vehicle()
  if v and N.GET_PED_IN_VEHICLE_SEAT(v, -1) == me() then return v end
  return nil
end
local function control(c) return Nb.IS_CONTROL_PRESSED(2, c) or Nb.IS_DISABLED_CONTROL_PRESSED(2, c) end
local function angle_diff(a, b) return math.abs((a - b + 180) % 360 - 180) end

--- state ------------------------------------------------------------------------------------------

local state = {
  indicator = nil,       -- "left", "right", "hazard" or nil
  indicator_heading = 0, -- the heading when it went on
  turned = false,        -- the car turned the indicated way past the cancel angle
  belt = storage.get("belt", true),
  chime = storage.get("chime", true),
  engine_off = {},       -- [vehicle] = true while the player keeps that engine off
  cruise = nil,          -- target speed in m/s, or nil
  lights = 0,            -- 0 automatic, 1 off, 2 on
  beams = false,
  last_vehicle = 0,
}
V.state, V.config = state, config

local function set_indicators(v, left, right)
  N.SET_VEHICLE_INDICATOR_LIGHTS(v, 1, left)   -- 1: left
  N.SET_VEHICLE_INDICATOR_LIGHTS(v, 0, right)  -- 0: right
end
local function indicate(which)
  local v = vehicle()
  if not v then return end
  if state.indicator == which then which = nil end  -- the same key again turns it off
  state.indicator = which
  state.indicator_heading = Nf.GET_ENTITY_HEADING(v)
  state.turned = false
  set_indicators(v, which == "left" or which == "hazard", which == "right" or which == "hazard")
  beep()
end
V.indicate = indicate

local function set_belt(on)
  state.belt = on
  storage.set("belt", on)
  N.SET_PED_CONFIG_FLAG(me(), FLAG_FLY_THROUGH_WINDSCREEN, not on)
  if vehicle() then notify(on and "Seatbelt on" or "Seatbelt off") beep(on and "SELECT" or "BACK") end
end
V.set_belt = set_belt

local function set_engine(v, on)
  state.engine_off[v] = (not on) or nil
  N.SET_VEHICLE_ENGINE_ON(v, on, true)
  if not on then state.cruise = nil end
  notify(on and "Engine on" or "Engine off")
end
local function toggle_engine()
  local v = driving()
  if not v then return end
  set_engine(v, state.engine_off[v] ~= nil)
end
V.toggle_engine = toggle_engine

local function toggle_cruise()
  local v = driving()
  if not v then return end
  if state.cruise then
    state.cruise = nil
    notify("Cruise control off")
  else
    local speed = Nf.GET_ENTITY_SPEED(v)
    if speed < 5.0 then notify("Cruise control: drive faster than 18 km/h first") return end
    state.cruise = speed
    notify(string.format("Cruise control: %d km/h (%d mph)", math.floor(speed * 3.6 + 0.5),
      math.floor(speed * 2.237 + 0.5)))
  end
  beep()
end
V.toggle_cruise = toggle_cruise

--- menu -------------------------------------------------------------------------------------------

local main = Menu.new("Vehicle Controls", "VEHICLE")
main:Action("Left indicator", function() indicate("left") end)
main:Action("Right indicator", function() indicate("right") end)
main:Action("Hazard lights", function() indicate("hazard") end)
V.belt_item = main:Toggle("Seatbelt", state.belt, set_belt)
main:Toggle("Chime when unbuckled", state.chime, function(v) state.chime = v storage.set("chime", v) end)
main:Action("Engine on / off", toggle_engine)
main:Action("Cruise control on / off", toggle_cruise)

local doors = Menu.new("Doors and windows", "DOORS")
local door_names = {"Front left door", "Front right door", "Rear left door", "Rear right door", "Hood", "Trunk"}
for i, name in ipairs(door_names) do
  doors:Action(name, function()
    local v = vehicle()
    if not v then return end
    local d = i - 1
    if Nf.GET_VEHICLE_DOOR_ANGLE_RATIO(v, d) > 0.1 then N.SET_VEHICLE_DOOR_SHUT(v, d, false)
    else N.SET_VEHICLE_DOOR_OPEN(v, d, false, false) end
  end)
end
doors:Action("Close all doors", function()
  local v = vehicle()
  if v then for d = 0, 5 do N.SET_VEHICLE_DOOR_SHUT(v, d, false) end end
end)
local window_down = {}
for i, name in ipairs({"Front left window", "Front right window", "Rear left window", "Rear right window"}) do
  doors:Action(name, function()
    local v = vehicle()
    if not v then return end
    local w = i - 1
    window_down[w] = not window_down[w]
    if window_down[w] then N.ROLL_DOWN_WINDOW(v, w) else N.ROLL_UP_WINDOW(v, w) end
  end)
end
main:Submenu("Doors and windows", doors)

local lights = Menu.new("Lights and more", "LIGHTS")
lights:List("Headlights", {"Automatic", "Off", "On"}, 1, function(_, i)
  state.lights = i - 1
  local v = vehicle()
  if v then N.SET_VEHICLE_LIGHTS(v, state.lights) end
end)
lights:Toggle("High beams", false, function(on)
  state.beams = on
  local v = vehicle()
  if v then N.SET_VEHICLE_FULLBEAM(v, on) end
end)
local interior = false
lights:Action("Interior light", function()
  local v = vehicle()
  if not v then return end
  interior = not interior
  N.SET_VEHICLE_INTERIORLIGHT(v, interior)
end)
lights:Action("Convertible roof", function()
  local v = vehicle()
  if not v then return end
  if not Nb.IS_VEHICLE_A_CONVERTIBLE(v, false) then notify("This car has no convertible roof") return end
  if N.GET_CONVERTIBLE_ROOF_STATE(v) == 0 then N.LOWER_CONVERTIBLE_ROOF(v, false)
  else N.RAISE_CONVERTIBLE_ROOF(v, false) end
end)
lights:Action("Radio off", function()
  local v = vehicle()
  if v then N.SET_VEH_RADIO_STATION(v, "OFF") end
end)
main:Submenu("Lights and more", lights)
V.menus = {main = main, doors = doors, lights = lights}

--- every frame ------------------------------------------------------------------------------------

local unbuckled_warned = 0
local function update()
  local p = me()
  local v = vehicle()
  -- The seatbelt is a ped flag: keep it set (the game resets it with the player model, e.g. after
  -- a character switch or death).
  N.SET_PED_CONFIG_FLAG(p, FLAG_FLY_THROUGH_WINDSCREEN, not state.belt)
  if not v then
    state.indicator, state.cruise, state.last_vehicle = nil, nil, 0
    return
  end
  if v ~= state.last_vehicle then
    state.last_vehicle = v
    state.indicator, state.cruise = nil, nil
    if state.lights ~= 0 then N.SET_VEHICLE_LIGHTS(v, state.lights) end
  end
  local drives = N.GET_PED_IN_VEHICLE_SEAT(v, -1) == p
  -- An engine the player turned off stays off (the game starts it when you accelerate).
  if state.engine_off[v] then N.SET_VEHICLE_ENGINE_ON(v, false, true) end
  -- Indicators: off once the car has turned the indicated way and straightened out again.
  if state.indicator == "left" or state.indicator == "right" then
    local diff = angle_diff(Nf.GET_ENTITY_HEADING(v), state.indicator_heading)
    if diff >= config.turn_cancel_degrees then state.turned = true end
    if state.turned then
      state.indicator = nil
      set_indicators(v, false, false)
    end
  end
  if not drives then return end
  local speed = Nf.GET_ENTITY_SPEED(v)
  -- Unbuckled chime when the car starts moving.
  if not state.belt and state.chime and speed > 3.0 and game.time() - unbuckled_warned > 30000 then
    unbuckled_warned = game.time()
    beep("TIMER")
    notify("Seatbelt is off (Numpad 0)")
  end
  -- Cruise control: tops the speed up to the target while the accelerator is up; the brake or a
  -- crash (sudden speed loss) turns it off.
  if state.cruise then
    if control(INPUT_BRAKE) or speed < state.cruise * 0.5 or Nb.IS_ENTITY_IN_AIR(v) then
      state.cruise = nil
      notify("Cruise control off")
    elseif not control(INPUT_ACCELERATE) and speed < state.cruise then
      N.SET_VEHICLE_FORWARD_SPEED(v, math.min(state.cruise, speed + 7.5 * math.min(Nf.GET_FRAME_TIME(), 0.1)))
    elseif control(INPUT_ACCELERATE) and speed > state.cruise then
      state.cruise = speed  -- accelerating past it sets a new speed
    end
  end
end

function tick()
  if key.pressed(config.left_key) then indicate("left") end
  if key.pressed(config.right_key) then indicate("right") end
  if key.pressed(config.hazard_key) then indicate("hazard") end
  if key.pressed(config.belt_key) then set_belt(not state.belt) V.belt_item.value = state.belt end
  if key.pressed(config.engine_key) then toggle_engine() end
  if key.pressed(config.cruise_key) then toggle_cruise() end
  local ok, err = pcall(update)
  if not ok then log("update failed: " .. tostring(err)) end
  Menu.Update(config.menu_key, main)
end

log("Vehicle Controls loaded: " .. config.menu_key .. " opens the menu")
