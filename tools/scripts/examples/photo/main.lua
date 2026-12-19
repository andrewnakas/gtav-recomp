-- Photo Mode: a free camera for screenshots, an original example mod in the spirit of the
-- popular PC freecam and photo mode scripts.
--
-- Numpad Enter starts and ends it (change it in `config` below; it is also in the controller's
-- Mods menu, RB + D-pad Right). While it is on:
--   move (WASD / left stick)   fly          look (mouse / right stick)   turn
--   jump                       up           duck (crouch)                down
--   sprint                     faster
--   its menu (also on screen)  freeze time, filter, field of view, roll, speed, HUD
-- F10 (the runtime's screenshot key) saves the picture. The player stays where they were.

local Menu = require("menu")
local ui = require("ui")
local P = require("photo_shared")

local config = {toggle_key = "Keypad Enter", max_distance = 200.0, speed = 6.0, fast = 4.0, look_speed = 120.0}
local INPUT_LOOK_LR, INPUT_LOOK_UD, INPUT_MOVE_LR, INPUT_MOVE_UD = 1, 2, 30, 31
local INPUT_SPRINT, INPUT_JUMP, INPUT_DUCK = 21, 22, 36

local FILTERS = {
  {"None", nil}, {"Black and white", "CAMERA_BW"}, {"Security camera", "CAMERA_secuirity"},
  {"Red mist", "REDMIST"}, {"Soft blur", "hud_def_blur"}, {"Hazy", "Drunk"}, {"Dreamy", "drug_flying_base"},
  {"Phone 1", "phone_cam1"}, {"Phone 2", "phone_cam2"}, {"Phone 3", "phone_cam3"}, {"Phone 4", "phone_cam4"},
  {"Phone 5", "phone_cam5"}, {"Phone 6", "phone_cam6"},
}
local state = {active = false, x = 0, y = 0, z = 0, pitch = 0, yaw = 0, roll = 0, fov = 50.0, frozen = false,
  filter = 1, hud = false, speed = 1.0}
local cam = nil
P.state, P.config = state, config
P.cam = function() return cam end

local function apply_filter()
  local f = FILTERS[state.filter][2]
  if f then N.SET_TIMECYCLE_MODIFIER(f) else N.CLEAR_TIMECYCLE_MODIFIER() end
end

local function start()
  if state.active then return end
  state.x, state.y, state.z = Nv.GET_GAMEPLAY_CAM_COORD()
  state.pitch, state.roll, state.yaw = Nv.GET_GAMEPLAY_CAM_ROT(2)
  state.roll = 0.0
  state.fov = Nf.GET_GAMEPLAY_CAM_FOV()
  cam = N.CREATE_CAM("DEFAULT_SCRIPTED_CAMERA", false)
  N.SET_CAM_COORD(cam, state.x, state.y, state.z)
  N.SET_CAM_ROT(cam, state.pitch, state.roll, state.yaw, 2)
  N.SET_CAM_FOV(cam, state.fov)
  N.SET_CAM_ACTIVE(cam, true)
  N.RENDER_SCRIPT_CAMS(true, false, 0, true, false)
  state.active = true
  apply_filter()
end
local function stop()
  if not state.active then return end
  state.active = false
  N.RENDER_SCRIPT_CAMS(false, false, 0, true, false)
  if cam then N.DESTROY_CAM(cam, false) cam = nil end
  if state.frozen then N.SET_TIME_SCALE(1.0) state.frozen = false end
  N.CLEAR_TIMECYCLE_MODIFIER()
end
P.start, P.stop = start, stop

local photo = Menu.new("Photo Mode", "PHOTO")
photo:Toggle("Freeze time", false, function(v)
  state.frozen = v
  N.SET_TIME_SCALE(v and 0.0 or 1.0)
end)
local names = {}
for i, f in ipairs(FILTERS) do names[i] = f[1] end
photo:List("Filter", names, 1, function(_, i) state.filter = i apply_filter() end)
photo:List("Field of view", {"20", "30", "40", "50", "60", "70", "80", "100"}, 4, function(v) state.fov = tonumber(v) + 0.0 end)
photo:List("Roll", {"-30", "-15", "0", "15", "30"}, 3, function(v) state.roll = tonumber(v) + 0.0 end)
photo:List("Camera speed", {"Slow", "Normal", "Fast"}, 2, function(_, i) state.speed = ({0.3, 1.0, 3.0})[i] end)
photo:Toggle("Show the HUD", false, function(v) state.hud = v end)
photo:Action("Leave photo mode", stop)

local main = Menu.new("Photo Mode", "PHOTO")
main:Action("Start photo mode", function() start() Menu.Open(photo) end)
P.menus = {main = main, photo = photo}

local function fly()
  N.DISABLE_ALL_CONTROL_ACTIONS(0)
  local dt = math.min(0.1, game.time() - (state.last or game.time())) / 1000.0
  state.last = game.time()
  if dt <= 0 then dt = 1 / 60 end
  -- Look (only while the menu doesn't need the mouse).
  if not mouse.is_free() then
    state.yaw = state.yaw - Nf.GET_DISABLED_CONTROL_NORMAL(0, INPUT_LOOK_LR) * config.look_speed * dt * 4
    state.pitch = math.max(-89.0, math.min(89.0, state.pitch - Nf.GET_DISABLED_CONTROL_NORMAL(0, INPUT_LOOK_UD) * config.look_speed * dt * 4))
  end
  local ry, rp = math.rad(state.yaw), math.rad(state.pitch)
  local fx, fy, fz = -math.sin(ry) * math.cos(rp), math.cos(ry) * math.cos(rp), math.sin(rp)
  local rx, rry = math.cos(ry), math.sin(ry)
  local fwd, side = -Nf.GET_DISABLED_CONTROL_NORMAL(0, INPUT_MOVE_UD), Nf.GET_DISABLED_CONTROL_NORMAL(0, INPUT_MOVE_LR)
  local up = (Nb.IS_DISABLED_CONTROL_PRESSED(0, INPUT_JUMP) and 1 or 0) - (Nb.IS_DISABLED_CONTROL_PRESSED(0, INPUT_DUCK) and 1 or 0)
  local speed = config.speed * state.speed * (Nb.IS_DISABLED_CONTROL_PRESSED(0, INPUT_SPRINT) and config.fast or 1.0) * dt
  local nx = state.x + (fx * fwd + rx * side) * speed
  local ny = state.y + (fy * fwd + rry * side) * speed
  local nz = state.z + (fz * fwd + up) * speed
  -- Stay near the player (the world isn't loaded far away).
  local px, py, pz = Nv.GET_ENTITY_COORDS(N.PLAYER_PED_ID(), true)
  local d = math.sqrt((nx - px) ^ 2 + (ny - py) ^ 2 + (nz - pz) ^ 2)
  if d < config.max_distance then state.x, state.y, state.z = nx, ny, nz end
  N.SET_CAM_COORD(cam, state.x, state.y, state.z)
  N.SET_CAM_ROT(cam, state.pitch, state.roll, state.yaw, 2)
  N.SET_CAM_FOV(cam, state.fov)
  if not state.hud then N.HIDE_HUD_AND_RADAR_THIS_FRAME() end
end

function on_stop() stop() end

function tick()
  if key.pressed(config.toggle_key) then
    if state.active then stop() Menu.Close() else start() end
  end
  if state.active then
    local ok, err = pcall(fly)
    if not ok then log("photo mode failed: " .. tostring(err)) stop() end
    if not Menu.IsOpen() and Nb.IS_ENTITY_DEAD(N.PLAYER_PED_ID()) then stop() end
    ui.text("PHOTO MODE   " .. config.toggle_key .. " leaves   F10 screenshot", 0.5, 0.95,
      {centre = true, scale = 0.3, colour = {255, 255, 255, 160}})
  end
  Menu.Update(nil, main)
end

log("Photo Mode loaded: " .. config.toggle_key .. " starts it")
