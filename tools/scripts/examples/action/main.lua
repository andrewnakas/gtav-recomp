-- Action Moves: bullet time, shoot-dodge slow motion and ragdoll on demand, an original example mod.
--
-- Keys (change them in `config` below; the menu is also in the controller's Mods menu):
--   =   menu
--   .   bullet time on / off: the world slows down while the meter (bottom left) lasts; it
--       refills when bullet time is off
--   ,   ragdoll: fall over like a doll; hold the key to stay down
-- Jumping while aiming slows time for a moment by itself (shoot-dodge), without using the meter.

local Menu = require("menu")
local ui = require("ui")
local A = require("action_shared")

local config = {
  menu_key = "Equals", bullet_key = "Period", ragdoll_key = "Comma",
  slow_scale = 0.3,       -- time scale in bullet time
  drain_seconds = 8.0,    -- a full meter lasts this long (in real seconds)
  refill_seconds = 20.0,  -- and refills in this long
  dodge_seconds = 1.6,    -- shoot-dodge slow motion (real seconds)
}
local INPUT_JUMP = 22

local on = {dodge = storage.get("dodge", true), meter = storage.get("meter", true), tint = storage.get("tint", true)}
local state = {bullet = false, meter = 1.0, dodge_until = 0, scale = 1.0}
A.on, A.state, A.config = on, state, config

local function me() return N.PLAYER_PED_ID() end
local function real_now() return game.time() end  -- game.time() is wall-clock milliseconds

local function apply_scale(scale)
  if scale == state.scale then return end
  state.scale = scale
  N.SET_TIME_SCALE(scale)
  if scale < 1.0 and on.tint then
    N.SET_TIMECYCLE_MODIFIER("REDMIST_blend")
    N.SET_TIMECYCLE_MODIFIER_STRENGTH(0.35)
  else
    N.CLEAR_TIMECYCLE_MODIFIER()
  end
end

local function set_bullet(v)
  if v and state.meter < 0.05 then return end
  state.bullet = v
  N.PLAY_SOUND_FRONTEND(-1, v and "SELECT" or "BACK", "HUD_FRONTEND_DEFAULT_SOUNDSET", true)
end
A.set_bullet = set_bullet

local function ragdoll(ms)
  local p = me()
  if not Nb.IS_PED_ON_FOOT(p) then return end
  N.SET_PED_TO_RAGDOLL(p, ms, ms, 0, false, false, false)
end
A.ragdoll = ragdoll

local main = Menu.new("Action Moves", "ACTION")
main:Action("Bullet time on / off", function() set_bullet(not state.bullet) end)
main:Toggle("Slow motion when jumping while aiming", on.dodge, function(v) on.dodge = v storage.set("dodge", v) end)
main:Toggle("Show the meter", on.meter, function(v) on.meter = v storage.set("meter", v) end)
main:Toggle("Red tint in slow motion", on.tint, function(v) on.tint = v storage.set("tint", v) end)
main:Action("Ragdoll", function() ragdoll(2500) end)
A.menus = {main = main}

local last = real_now()
local function update()
  local now = real_now()
  local dt = math.min(0.25, (now - last) / 1000.0)
  last = now
  local p = me()
  if Nb.IS_ENTITY_DEAD(p) then state.bullet, state.dodge_until = false, 0 end
  -- Shoot-dodge: a jump while aiming slows time for a moment.
  if on.dodge and Nb.IS_PED_ON_FOOT(p) and Nb.IS_PLAYER_FREE_AIMING(N.PLAYER_ID())
      and Nb.IS_CONTROL_JUST_PRESSED(0, INPUT_JUMP) then
    state.dodge_until = now + config.dodge_seconds * 1000
  end
  -- The meter drains in bullet time and refills outside it (real time, not game time).
  if state.bullet then
    state.meter = state.meter - dt / config.drain_seconds
    if state.meter <= 0 then state.meter = 0 set_bullet(false) end
  else
    state.meter = math.min(1.0, state.meter + dt / config.refill_seconds)
  end
  local slow = state.bullet or now < state.dodge_until
  apply_scale(slow and config.slow_scale or 1.0)
  -- Holding the ragdoll key keeps the player down.
  if key.down(config.ragdoll_key) and Nb.IS_PED_RAGDOLL(p) then N.RESET_PED_RAGDOLL_TIMER(p) end
  if on.meter and (state.bullet or state.meter < 1.0) then
    ui.bar("BULLET TIME", state.meter, 0.02, 0.72, {width = 0.12, colour = state.bullet and {230, 80, 60, 230} or nil})
  end
end

function tick()
  if key.pressed(config.bullet_key) then set_bullet(not state.bullet) end
  if key.pressed(config.ragdoll_key) then ragdoll(1500) end
  local ok, err = pcall(update)
  if not ok then log("update failed: " .. tostring(err)) end
  Menu.Update(config.menu_key, main)
end

-- Turned off, reloaded or stopped by an error: the world must not stay in slow motion.
function on_stop()
  N.SET_TIME_SCALE(1.0)
  N.CLEAR_TIMECYCLE_MODIFIER()
end

log("Action Moves loaded: " .. config.menu_key .. " opens the menu")
