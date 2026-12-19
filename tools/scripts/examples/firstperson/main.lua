-- First Person: a first-person view for the Xbox 360 game (first person came with the later
-- releases). An original example mod.
--
-- Keys (change them in `config` below; the menu is also in the controller's Mods menu):
--   -            first person on / off
--   Shift + -    menu: field of view, on foot / in vehicles, head bob
-- The camera sits at the player's eyes and turns with the game's own camera, so mouse and stick
-- look, aiming and shooting work as usual. The game's view key (V / Back) still switches its own
-- third-person views underneath.

local Menu = require("menu")
local F = require("firstperson_shared")

local config = {toggle_key = "Minus", menu_mod = "Left Shift", eye_forward = 0.15, eye_up = 0.06}
local SKEL_HEAD = 31086

local settings = {
  fov = storage.get("fov", 65), on_foot = storage.get("on_foot", true), in_vehicles = storage.get("in_vehicles", true),
  bob = storage.get("bob", true), enabled = storage.get("enabled", false),
}
local cam = nil
local state = {rendering = false, phase = 0}
F.settings, F.config, F.state = settings, config, state
F.cam = function() return cam end

local function me() return N.PLAYER_PED_ID() end

local function cam_on()
  if not cam then
    cam = N.CREATE_CAM("DEFAULT_SCRIPTED_CAMERA", false)
    N.SET_CAM_NEAR_CLIP(cam, 0.05)
  end
  N.SET_CAM_FOV(cam, settings.fov + 0.0)
  N.SET_CAM_ACTIVE(cam, true)
  N.RENDER_SCRIPT_CAMS(true, false, 0, true, false)
  state.rendering = true
end
local function cam_off()
  if state.rendering then N.RENDER_SCRIPT_CAMS(false, false, 0, true, false) end
  if cam then N.SET_CAM_ACTIVE(cam, false) end
  state.rendering = false
end
local function destroy()
  cam_off()
  if cam then N.DESTROY_CAM(cam, false) cam = nil end
end

local function set_enabled(v)
  settings.enabled = v
  storage.set("enabled", v)
  if not v then cam_off() end
end
F.set_enabled = set_enabled

local main = Menu.new("First Person", "CAMERA")
F.enabled_item = main:Toggle("First person", settings.enabled, set_enabled)
local fovs = {50, 55, 60, 65, 70, 75, 80, 90}
local fov_index = 4
for i, f in ipairs(fovs) do if f == settings.fov then fov_index = i end end
main:List("Field of view", {"50", "55", "60", "65", "70", "75", "80", "90"}, fov_index, function(_, i)
  settings.fov = fovs[i]
  storage.set("fov", settings.fov)
  if cam then N.SET_CAM_FOV(cam, settings.fov + 0.0) end
end)
main:Toggle("On foot", settings.on_foot, function(v) settings.on_foot = v storage.set("on_foot", v) end)
main:Toggle("In vehicles", settings.in_vehicles, function(v) settings.in_vehicles = v storage.set("in_vehicles", v) end)
main:Toggle("Head bob when running", settings.bob, function(v) settings.bob = v storage.set("bob", v) end)
F.menus = {main = main}

local function wanted_here(p)
  if Nb.IS_ENTITY_DEAD(p) then return false end
  if Nb.IS_PED_IN_ANY_VEHICLE(p, false) then return settings.in_vehicles end
  return settings.on_foot
end

local function place(p)
  local pitch, _, yaw = Nv.GET_GAMEPLAY_CAM_ROT(2)
  local rp, ry = math.rad(pitch), math.rad(yaw)
  local fx, fy, fz = -math.sin(ry) * math.cos(rp), math.cos(ry) * math.cos(rp), math.sin(rp)
  local hx, hy, hz = Nv.GET_PED_BONE_COORDS(p, SKEL_HEAD, 0.0, 0.0, 0.0)
  local bob = 0.0
  if settings.bob and Nb.IS_PED_ON_FOOT(p) then
    local speed = Nf.GET_ENTITY_SPEED(p)
    if speed > 1.0 then
      state.phase = state.phase + speed * Nf.GET_FRAME_TIME() * 2.2
      bob = math.sin(state.phase * 2) * 0.012 * math.min(speed, 7.0) / 7.0
    end
  end
  local d = config.eye_forward
  N.SET_CAM_COORD(cam, hx + fx * d, hy + fy * d, hz + config.eye_up + fz * d + bob)
  N.SET_CAM_ROT(cam, pitch, 0.0, yaw, 2)
end

local function update()
  local p = me()
  if settings.enabled and wanted_here(p) then
    if not state.rendering then cam_on() end
    place(p)
  elseif state.rendering then
    cam_off()
  end
end

function on_stop() destroy() end  -- never leave the game looking through a dead camera

function tick()
  if key.pressed(config.toggle_key) then
    if key.down(config.menu_mod) then
      if Menu.IsOpen() then Menu.Close() else Menu.Open(main) end
    else
      set_enabled(not settings.enabled)
      F.enabled_item.value = settings.enabled
    end
  end
  local ok, err = pcall(update)
  if not ok then log("update failed: " .. tostring(err)) cam_off() end
  Menu.Update(nil, main)
end

log("First Person loaded: " .. config.toggle_key .. " toggles it")
