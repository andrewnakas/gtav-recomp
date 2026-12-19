-- Superpowers: flight, super jump, super speed, force push and super punch, an original example mod.
--
-- Numpad / opens the menu (keyboard, mouse, touch; controller: the Mods menu, RB + D-pad Right).
-- Each power has a switch in the menu (remembered). Hotkeys (change them in `config` below):
--   Numpad *   take off / land (flight on)
--   Numpad -   force push: everyone and every car near you flies away
-- Flying uses the game's own controls: move (left stick / WASD) flies where the camera looks,
-- sprint is faster, jump climbs, duck (crouch) sinks. Landing: the hotkey, or touch the ground
-- while sinking.

local Menu = require("menu")
local P = require("powers_shared")

local config = {
  menu_key = "Keypad /", fly_key = "Keypad *", push_key = "Keypad -",
  fly_speed = 25.0, fly_sprint_speed = 70.0, climb_speed = 15.0,
  push_radius = 18.0, push_force = 45.0,
  run_boost = 2.2,  -- super speed: extra forward speed while sprinting on foot (m/s added per frame, capped)
  punch_force = 60.0,
}
local INPUT_MOVE_LR, INPUT_MOVE_UD, INPUT_SPRINT, INPUT_JUMP, INPUT_DUCK = 30, 31, 21, 22, 36

local on = {
  flight = storage.get("flight", true), jump = storage.get("jump", true), speed = storage.get("speed", false),
  push = storage.get("push", true), punch = storage.get("punch", false), tough = storage.get("tough", true),
}
local state = {flying = false, fall_guard = false}
P.on, P.state, P.config = on, state, config

local function me() return N.PLAYER_PED_ID() end
local function notify(text)
  N.BEGIN_TEXT_COMMAND_THEFEED_POST("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(text)
  N.END_TEXT_COMMAND_THEFEED_POST_TICKER(false, false)
end
local function control(c) return Nb.IS_CONTROL_PRESSED(0, c) or Nb.IS_DISABLED_CONTROL_PRESSED(0, c) end
local function axis(c) return Nf.GET_DISABLED_CONTROL_NORMAL(0, c) end
local function on_foot(p) return Nb.IS_PED_ON_FOOT(p) and not Nb.IS_ENTITY_DEAD(p) end

-- The camera's forward vector (pitch included) and its flat right vector.
local function camera_axes()
  local pitch, _, yaw = Nv.GET_GAMEPLAY_CAM_ROT(2)
  local p, y = math.rad(pitch), math.rad(yaw)
  local fx, fy, fz = -math.sin(y) * math.cos(p), math.cos(y) * math.cos(p), math.sin(p)
  local rx, ry = math.cos(y), math.sin(y)
  return fx, fy, fz, rx, ry, yaw
end

--- flight -----------------------------------------------------------------------------------------

local function start_flying()
  local p = me()
  if not on_foot(p) then notify("Get out of the vehicle to fly") return end
  state.flying = true
  N.SET_PED_CAN_RAGDOLL(p, false)
  N.SET_ENTITY_HAS_GRAVITY(p, false)
  N.CLEAR_PED_TASKS(p)
  N.TASK_SKY_DIVE(p)
  state.rise_until = game.time() + 700  -- climb off the ground first
end
local function stop_flying()
  local p = me()
  state.flying = false
  N.SET_ENTITY_HAS_GRAVITY(p, true)
  N.SET_PED_CAN_RAGDOLL(p, true)
  N.CLEAR_PED_TASKS(p)
end
P.start_flying, P.stop_flying = start_flying, stop_flying

local function fly(p)
  local fx, fy, fz, rx, ry, yaw = camera_axes()
  local fwd, side = -axis(INPUT_MOVE_UD), axis(INPUT_MOVE_LR)
  local speed = control(INPUT_SPRINT) and config.fly_sprint_speed or config.fly_speed
  local vx = (fx * fwd + rx * side) * speed
  local vy = (fy * fwd + ry * side) * speed
  local vz = fz * fwd * speed
  if control(INPUT_JUMP) or game.time() < (state.rise_until or 0) then vz = vz + config.climb_speed end
  if control(INPUT_DUCK) then vz = vz - config.climb_speed end
  N.SET_ENTITY_VELOCITY(p, vx, vy, vz)
  N.SET_ENTITY_HEADING(p, yaw)
  -- Sinking onto the ground lands.
  if vz < 0 and Nf.GET_ENTITY_HEIGHT_ABOVE_GROUND(p) < 1.5 then stop_flying() end
end

--- force push and punch ---------------------------------------------------------------------------

local function push_from(px, py, pz, radius, force, skip)
  local moved = 0
  local function shove(e, is_ped)
    if e == skip or not Nb.DOES_ENTITY_EXIST(e) then return end
    local x, y, z = Nv.GET_ENTITY_COORDS(e, true)
    local dx, dy = x - px, y - py
    local d = math.sqrt(dx * dx + dy * dy + (z - pz) ^ 2)
    if d > radius or d < 0.1 then return end
    local k = force * (1.0 - d / radius * 0.6) / d
    if is_ped then N.SET_PED_TO_RAGDOLL(e, 3000, 4000, 0, false, false, false) end
    N.APPLY_FORCE_TO_ENTITY(e, 1, dx * k, dy * k, force * 0.35, 0.0, 0.0, 0.0, 0, false, true, true, false, true)
    moved = moved + 1
  end
  for _, ped in ipairs(world.peds()) do shove(ped, true) end
  for _, veh in ipairs(world.vehicles()) do shove(veh, false) end
  return moved
end

local function force_push()
  local p = me()
  local x, y, z = Nv.GET_ENTITY_COORDS(p, true)
  N.SHAKE_GAMEPLAY_CAM("SMALL_EXPLOSION_SHAKE", 0.4)
  N.PLAY_SOUND_FRONTEND(-1, "SELECT", "HUD_FRONTEND_DEFAULT_SOUNDSET", true)
  local n = push_from(x, y, z, config.push_radius, config.push_force, p)
  P.last_push = n
  return n
end
P.force_push = force_push

-- Super punch: a ped the player has just hurt with a melee hit flies off.
local function punch(p)
  if not Nb.IS_PED_IN_MELEE_COMBAT(p) then return end
  local x, y, z = Nv.GET_ENTITY_COORDS(p, true)
  for _, ped in ipairs(world.peds()) do
    if ped ~= p and Nb.HAS_ENTITY_BEEN_DAMAGED_BY_ENTITY(ped, p, true) then
      local ex, ey, ez = Nv.GET_ENTITY_COORDS(ped, true)
      if (ex - x) ^ 2 + (ey - y) ^ 2 < 16.0 then
        local dx, dy = ex - x, ey - y
        local d = math.max(0.1, math.sqrt(dx * dx + dy * dy))
        N.SET_PED_TO_RAGDOLL(ped, 3000, 4000, 0, false, false, false)
        N.APPLY_FORCE_TO_ENTITY(ped, 1, dx / d * config.punch_force, dy / d * config.punch_force,
          config.punch_force * 0.4, 0.0, 0.0, 0.0, 0, false, true, true, false, true)
      end
      N.CLEAR_ENTITY_LAST_DAMAGE_ENTITY(ped)
    end
  end
end

--- menu -------------------------------------------------------------------------------------------

local main = Menu.new("Superpowers", "POWERS")
local function switch(label, name, after)
  return main:Toggle(label, on[name], function(v)
    on[name] = v
    storage.set(name, v)
    if after then after(v) end
  end)
end
switch("Flight (" .. config.fly_key .. ")", "flight", function(v) if not v and state.flying then stop_flying() end end)
main:Action("Take off / land", function()
  if state.flying then stop_flying() elseif on.flight then start_flying() end
end)
switch("Super jump, no fall damage", "jump")
switch("Super speed", "speed")
switch("Force push (" .. config.push_key .. ")", "push")
main:Action("Force push now", function() if on.push then force_push() end end)
switch("Super punch", "punch")
switch("Bulletproof and fireproof", "tough", function(v) if not v then N.SET_ENTITY_PROOFS(me(), false, false, false, false, false, false, false, false) end end)
P.menus = {main = main}

--- every frame ------------------------------------------------------------------------------------

local function update()
  local p = me()
  local pl = N.PLAYER_ID()
  if Nb.IS_ENTITY_DEAD(p) then
    if state.flying then stop_flying() end
    return
  end
  if on.tough then N.SET_ENTITY_PROOFS(p, true, true, true, false, false, false, false, false) end
  if state.flying then
    if Nb.IS_PED_IN_ANY_VEHICLE(p, false) then stop_flying() else fly(p) end
    return
  end
  if on.jump then
    N.SET_SUPER_JUMP_THIS_FRAME(pl)
    -- No fall damage: invincible (and no ragdoll) in the air and for a moment after landing, so the
    -- impact can't hurt. A fall kills on impact, before a script could put the health back.
    local in_air = Nb.IS_ENTITY_IN_AIR(p) or Nb.IS_PED_FALLING(p)
    if in_air then
      state.landed_at = nil
      if not state.fall_guard then
        state.fall_guard = true
        N.SET_ENTITY_INVINCIBLE(p, true)
        N.SET_PED_CAN_RAGDOLL(p, false)
      end
    elseif state.fall_guard then
      state.landed_at = state.landed_at or game.time()
      if game.time() - state.landed_at > 500 then
        state.fall_guard = false
        N.SET_ENTITY_INVINCIBLE(p, false)
        N.SET_PED_CAN_RAGDOLL(p, true)
      end
    end
  end
  if on.speed and on_foot(p) then
    N.SET_RUN_SPRINT_MULTIPLIER_FOR_PLAYER(pl, 1.49)
    if control(INPUT_SPRINT) and not Nb.IS_ENTITY_IN_AIR(p) then
      local vx, vy, vz = Nv.GET_ENTITY_VELOCITY(p)
      local s = math.sqrt(vx * vx + vy * vy)
      if s > 4.0 and s < 30.0 then
        local k = (s + config.run_boost) / s
        N.SET_ENTITY_VELOCITY(p, vx * k, vy * k, vz)
      end
    end
  end
  if on.punch then punch(p) end
end

function tick()
  if on.flight and key.pressed(config.fly_key) then
    if state.flying then stop_flying() else start_flying() end
  end
  if on.push and key.pressed(config.push_key) then force_push() end
  local ok, err = pcall(update)
  if not ok then log("update failed: " .. tostring(err)) end
  Menu.Update(config.menu_key, main)
end

-- Turned off or reloaded mid-air: gravity, ragdoll and damage back to normal.
function on_stop()
  local p = me()
  if state.flying then stop_flying() end
  if state.fall_guard then N.SET_ENTITY_INVINCIBLE(p, false) N.SET_PED_CAN_RAGDOLL(p, true) end
  N.SET_ENTITY_PROOFS(p, false, false, false, false, false, false, false, false)
end

log("Superpowers loaded: " .. config.menu_key .. " opens the menu")
