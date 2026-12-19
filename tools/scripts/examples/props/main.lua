-- Prop Placer: an original example mod in the spirit of the popular PC map editors.
--
-- Page Up opens the menu (change the keys in `config` below; it is also in the controller's Mods
-- menu): pick a prop and it floats in front of you, see-through. While placing:
--   Keypad 8 / 5   farther / closer        Keypad 4 / 6   lower / higher
--   Keypad 7 / 9   turn left / right       Page Down      place it (it stays, and is saved)
-- After placing, the next one of the same prop is ready; "Stop placing" in the menu ends it.
-- Placed props are saved and spawn again whenever you come within 300 m, after a restart too.
-- The menu can also remove the nearest prop, undo the last one or clear them all.

local Menu = require("menu")
local ui = require("ui")
local P = require("props_shared")

local config = {menu_key = "Page Up", place_key = "Page Down", spawn_radius = 300.0, despawn_radius = 400.0, max_props = 200}
local CATALOGUE = {
  {"Ramps", {{"Stunt ramp", "prop_mp_ramp_03"}, {"Small ramp", "prop_mp_ramp_01"}, {"Wide ramp", "prop_mp_ramp_02"},
    {"Jet ski ramp", "prop_jetski_ramp_01"}, {"Skate ramp", "prop_skate_flatramp"}, {"Skate kicker", "prop_skate_kickers"}}},
  {"Road", {{"Cone", "prop_roadcone02a"}, {"Barrier", "prop_barrier_work05"}, {"Concrete barrier", "prop_mp_barrier_02b"},
    {"Work light", "prop_worklight_03b"}, {"Sign: road closed", "prop_sign_road_03a"}, {"Barrel", "prop_barrel_02a"}}},
  {"Industrial", {{"Container", "prop_container_01a"}, {"Dumpster", "prop_dumpster_01a"}, {"Pallets", "prop_pallet_pile_01"},
    {"Crates", "prop_boxpile_07d"}, {"Gas tank", "prop_gas_tank_01a"}, {"Generator", "prop_generator_03b"}}},
  {"Furniture", {{"Bench", "prop_bench_01a"}, {"Picnic table", "prop_picnictable_01"}, {"Beach chair", "prop_beach_lilo_01"},
    {"Parasol", "prop_parasol_04b"}, {"BBQ", "prop_bbq_1"}, {"Tent", "prop_skid_tent_01"}}},
  {"Nature", {{"Palm", "prop_palm_fan_02_b"}, {"Bush", "prop_bush_med_03"}, {"Rock", "prop_rock_4_c"},
    {"Log", "prop_log_01"}, {"Hay bale", "prop_haybale_01"}, {"Flowers", "prop_plant_flower_01"}}},
}

local props = {}      -- {model, x, y, z, heading, handle}
local placing = nil   -- {model, name, handle, dist, dz, heading}
P.props, P.config, P.catalogue = props, config, CATALOGUE
P.placing = function() return placing end

local function me() return N.PLAYER_PED_ID() end
local function notify(text)
  N.BEGIN_TEXT_COMMAND_THEFEED_POST("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(text)
  N.END_TEXT_COMMAND_THEFEED_POST_TICKER(false, false)
end
local function load_model(model)
  if not Nb.IS_MODEL_IN_CDIMAGE(model) then return false end
  N.REQUEST_MODEL(model)
  local t0 = game.time()
  while not Nb.HAS_MODEL_LOADED(model) do
    if game.time() - t0 > 5000 then return false end
    wait(0)
  end
  return true
end
local function delete(handle)
  if handle and Nb.DOES_ENTITY_EXIST(handle) then
    N.SET_ENTITY_AS_MISSION_ENTITY(handle, true, true)
    N.DELETE_OBJECT(native.ref(handle))
  end
end

--- saved props ------------------------------------------------------------------------------------

local function save()
  local lines = {}
  for i, p in ipairs(props) do
    lines[i] = string.format("%d,%.2f,%.2f,%.2f,%.1f", p.model, p.x, p.y, p.z, p.heading)
  end
  P.saved = table.concat(lines, ";")
  storage.set("props", P.saved)
end
local function load_saved(text)
  P.saved = text or storage.get("props", "") or ""
  for entry in P.saved:gmatch("[^;]+") do
    local m, x, y, z, h = entry:match("^(%-?%d+),([^,]+),([^,]+),([^,]+),([^,]+)$")
    if m then props[#props + 1] = {model = tonumber(m), x = tonumber(x), y = tonumber(y), z = tonumber(z), heading = tonumber(h)} end
  end
end
-- (The test passes the saved text: storage belongs to whichever script is calling.)
P.save, P.reload = save, function(text)
  for _, p in ipairs(props) do delete(p.handle) end
  for i = #props, 1, -1 do props[i] = nil end
  load_saved(text)
end

local function spawn(p)
  if not load_model(p.model) then return end
  p.handle = N.CREATE_OBJECT_NO_OFFSET(p.model, p.x, p.y, p.z, false, false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(p.model)
  if p.handle == 0 then p.handle = nil return end
  N.SET_ENTITY_HEADING(p.handle, p.heading)
  N.FREEZE_ENTITY_POSITION(p.handle, true)
  N.SET_ENTITY_AS_MISSION_ENTITY(p.handle, true, true)
end

local function stream()
  local px, py = Nv.GET_ENTITY_COORDS(me(), true)
  for _, p in ipairs(props) do
    local d = math.sqrt((p.x - px) ^ 2 + (p.y - py) ^ 2)
    if p.handle and not Nb.DOES_ENTITY_EXIST(p.handle) then p.handle = nil end
    if not p.handle and d < config.spawn_radius then spawn(p)
    elseif p.handle and d > config.despawn_radius then delete(p.handle) p.handle = nil end
  end
end

--- placing ----------------------------------------------------------------------------------------

local function stop_placing()
  if placing then delete(placing.handle) placing = nil end
end
local function start_placing(name, model_name)
  stop_placing()
  local model = joaat(model_name)
  if not load_model(model) then notify("Prop Placer: " .. name .. " isn't in this game") return false end
  local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 6.0, 0.0)
  local h = N.CREATE_OBJECT_NO_OFFSET(model, x, y, z, false, false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
  if h == 0 then return false end
  N.SET_ENTITY_ALPHA(h, 170, false)
  N.SET_ENTITY_COLLISION(h, false, false)
  N.FREEZE_ENTITY_POSITION(h, true)
  placing = {model = model, name = name, handle = h, dist = 6.0, dz = 0.0, heading = Nf.GET_ENTITY_HEADING(me())}
  return true
end
P.start_placing, P.stop_placing = start_placing, stop_placing

local function place()
  if not placing then return nil end
  if #props >= config.max_props then notify("Prop Placer: " .. config.max_props .. " props is the most") return nil end
  local x, y, z = Nv.GET_ENTITY_COORDS(placing.handle, false)
  local p = {model = placing.model, x = x, y = y, z = z, heading = placing.heading}
  props[#props + 1] = p
  save()
  N.RESET_ENTITY_ALPHA(placing.handle)
  N.SET_ENTITY_COLLISION(placing.handle, true, true)
  N.SET_ENTITY_AS_MISSION_ENTITY(placing.handle, true, true)
  p.handle = placing.handle
  local model, name = placing.model, placing.name
  placing = nil
  N.PLAY_SOUND_FRONTEND(-1, "SELECT", "HUD_FRONTEND_DEFAULT_SOUNDSET", true)
  -- Straight on to the next one of the same.
  for _, cat in ipairs(CATALOGUE) do
    for _, item in ipairs(cat[2]) do if joaat(item[2]) == model and item[1] == name then start_placing(name, item[2]) end end
  end
  return p
end
P.place = place

local function move_ghost()
  local dt = Nf.GET_FRAME_TIME()
  if key.down("Keypad 8") then placing.dist = math.min(30.0, placing.dist + 6.0 * dt) end
  if key.down("Keypad 5") then placing.dist = math.max(2.0, placing.dist - 6.0 * dt) end
  if key.down("Keypad 6") then placing.dz = math.min(10.0, placing.dz + 1.5 * dt) end
  if key.down("Keypad 4") then placing.dz = math.max(-5.0, placing.dz - 1.5 * dt) end
  if key.down("Keypad 7") then placing.heading = (placing.heading + 90.0 * dt) % 360 end
  if key.down("Keypad 9") then placing.heading = (placing.heading - 90.0 * dt) % 360 end
  local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, placing.dist, 0.0)
  local ground = native.ref()
  if Nb.GET_GROUND_Z_FOR_3D_COORD(x, y, z + 5.0, ground, false) then z = ground:float() end
  N.SET_ENTITY_COORDS_NO_OFFSET(placing.handle, x, y, z + placing.dz, false, false, false)
  N.SET_ENTITY_HEADING(placing.handle, placing.heading)
  ui.text(string.format("PLACING %s   %s place   Keypad 8/5 distance  4/6 height  7/9 turn",
    placing.name:upper(), config.place_key), 0.5, 0.92, {centre = true, scale = 0.35, outline = true})
end

--- menu -------------------------------------------------------------------------------------------

local function nearest()
  local px, py, pz = Nv.GET_ENTITY_COORDS(me(), true)
  local best, best_d
  for i, p in ipairs(props) do
    local d = math.sqrt((p.x - px) ^ 2 + (p.y - py) ^ 2 + (p.z - pz) ^ 2)
    if not best_d or d < best_d then best, best_d = i, d end
  end
  return best, best_d
end
local function remove(i)
  if not props[i] then return end
  delete(props[i].handle)
  table.remove(props, i)
  save()
end
P.remove, P.nearest = remove, nearest

local main = Menu.new("Prop Placer", "BUILD")
for _, cat in ipairs(CATALOGUE) do
  local sub = Menu.new(cat[1], "PICK A PROP")
  for _, item in ipairs(cat[2]) do
    sub:Action(item[1], function() if start_placing(item[1], item[2]) then Menu.Close() end end)
  end
  main:Submenu(cat[1], sub)
end
main:Action("Stop placing", stop_placing)
main:Action("Undo the last prop", function() remove(#props) end)
main:Action("Remove the nearest prop", function()
  local i, d = nearest()
  if i and d < 25.0 then remove(i) else notify("Prop Placer: no prop of yours within 25 m") end
end)
main:Action("Remove all my props", function()
  for i = #props, 1, -1 do remove(i) end
end)
P.menus = {main = main}

load_saved()
local last_stream = 0

function on_stop()
  stop_placing()
  for _, p in ipairs(props) do delete(p.handle) p.handle = nil end
end

function tick()
  if placing then
    if not Nb.DOES_ENTITY_EXIST(placing.handle) or Nb.IS_ENTITY_DEAD(me()) then stop_placing()
    else
      local ok, err = pcall(move_ghost)
      if not ok then log("placing failed: " .. tostring(err)) stop_placing() end
      if placing and not Menu.IsOpen() and key.pressed(config.place_key) then place() end
    end
  end
  if game.time() - last_stream > 2000 then
    last_stream = game.time()
    local ok, err = pcall(stream)
    if not ok then log("streaming failed: " .. tostring(err)) end
  end
  Menu.Update(config.menu_key, main)
end

log(string.format("Prop Placer loaded: %d saved props, %s opens the menu", #props, config.menu_key))
