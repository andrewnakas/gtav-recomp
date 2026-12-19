-- Persistent Vehicles: cars you save stay where you left them, between sessions too. An original
-- example mod in the spirit of the popular PC "persistence" scripts.
--
-- Keys (change them in `config` below; the menu is also in the controller's Mods menu):
--   ;   menu: the saved cars (teleport to one, mark it on the map, forget it), save / forget
--   '   save the car you are in, or forget it if it is saved already
-- A saved car keeps its model, colours, plate, upgrades, wheels, tint, livery, extras and dirt.
-- It is put back where you last left it whenever you come within 250 m, and taken away again
-- (still saved) when you are 400 m away, so the game's streaming stays happy. A saved car that is
-- destroyed is forgotten.

local Menu = require("menu")
local P = require("persist_shared")

local config = {
  menu_key = "Semicolon", save_key = "Apostrophe",
  max_cars = 24, spawn_distance = 250.0, despawn_distance = 400.0,
  blips = true,
}
local MOD_SLOTS = 49  -- vehicle mod slots 0..48 (toggles are 17..22)

local cars = {}   -- id -> record (see snapshot); record.veh is the live vehicle (or nil)
local order = {}  -- ids, oldest first
P.cars, P.order, P.config = cars, order, config

local function me() return N.PLAYER_PED_ID() end
local function notify(text)
  N.BEGIN_TEXT_COMMAND_THEFEED_POST("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(text)
  N.END_TEXT_COMMAND_THEFEED_POST_TICKER(false, false)
end
local function u32(h) return h & 0xFFFFFFFF end
local function int_ref() return native.ref() end

--- saving -----------------------------------------------------------------------------------------

-- Everything needed to rebuild the car, as a flat table of numbers and strings.
local function snapshot(v, rec)
  rec = rec or {}
  rec.model = u32(N.GET_ENTITY_MODEL(v))
  rec.x, rec.y, rec.z = Nv.GET_ENTITY_COORDS(v, true)
  rec.h = Nf.GET_ENTITY_HEADING(v)
  local a, b = int_ref(), int_ref()
  N.GET_VEHICLE_COLOURS(v, a, b)
  rec.c1, rec.c2 = a:int(), b:int()
  N.GET_VEHICLE_EXTRA_COLOURS(v, a, b)
  rec.pearl, rec.wheelc = a:int(), b:int()
  local r, g, bl = int_ref(), int_ref(), int_ref()
  if Nb.GET_IS_VEHICLE_PRIMARY_COLOUR_CUSTOM(v) then
    N.GET_VEHICLE_CUSTOM_PRIMARY_COLOUR(v, r, g, bl)
    rec.cp = string.format("%d,%d,%d", r:int(), g:int(), bl:int())
  else rec.cp = nil end
  if Nb.GET_IS_VEHICLE_SECONDARY_COLOUR_CUSTOM(v) then
    N.GET_VEHICLE_CUSTOM_SECONDARY_COLOUR(v, r, g, bl)
    rec.cs = string.format("%d,%d,%d", r:int(), g:int(), bl:int())
  else rec.cs = nil end
  rec.plate = Ns.GET_VEHICLE_NUMBER_PLATE_TEXT(v) or ""
  rec.plate_style = N.GET_VEHICLE_NUMBER_PLATE_TEXT_INDEX(v)
  rec.wheels = N.GET_VEHICLE_WHEEL_TYPE(v)
  rec.tint = N.GET_VEHICLE_WINDOW_TINT(v)
  rec.livery = N.GET_VEHICLE_LIVERY(v)
  rec.dirt = Nf.GET_VEHICLE_DIRT_LEVEL(v)
  local mods, toggles, extras = {}, {}, {}
  for slot = 0, MOD_SLOTS - 1 do
    if slot >= 17 and slot <= 22 then
      if Nb.IS_TOGGLE_MOD_ON(v, slot) then toggles[#toggles + 1] = slot end
    else
      local m = N.GET_VEHICLE_MOD(v, slot)
      if m >= 0 then mods[#mods + 1] = slot .. ":" .. m end
    end
  end
  for e = 0, 14 do
    if Nb.DOES_EXTRA_EXIST(v, e) then extras[#extras + 1] = e .. ":" .. (Nb.IS_VEHICLE_EXTRA_TURNED_ON(v, e) and 1 or 0) end
  end
  rec.mods, rec.toggles, rec.extras = table.concat(mods, " "), table.concat(toggles, " "), table.concat(extras, " ")
  return rec
end

local FIELDS = {"model", "x", "y", "z", "h", "c1", "c2", "pearl", "wheelc", "cp", "cs", "plate", "plate_style",
  "wheels", "tint", "livery", "dirt", "mods", "toggles", "extras", "name"}
local NUMERIC = {model = true, x = true, y = true, z = true, h = true, c1 = true, c2 = true, pearl = true,
  wheelc = true, plate_style = true, wheels = true, tint = true, livery = true, dirt = true}
local function encode(rec)
  local out = {}
  for _, k in ipairs(FIELDS) do
    local v = rec[k]
    if v ~= nil then out[#out + 1] = k .. "=" .. tostring(v):gsub("[|=]", "") end
  end
  return table.concat(out, "|")
end
local function decode(text)
  local rec = {}
  for k, v in text:gmatch("([%w_]+)=([^|]*)") do rec[k] = NUMERIC[k] and tonumber(v) or v end
  return rec.model and rec or nil
end

P.encode, P.decode = encode, decode

local function save_all()
  storage.set("cars", table.concat(order, ","))
  for _, id in ipairs(order) do storage.set("car." .. id, encode(cars[id])) end
end
local function save_one(id) storage.set("car." .. id, encode(cars[id])) end

local function load_all()
  for id in (storage.get("cars", "") or ""):gmatch("[^,]+") do
    local rec = decode(storage.get("car." .. id, "") or "")
    if rec then cars[id] = rec order[#order + 1] = id end
  end
end

--- live vehicles ----------------------------------------------------------------------------------

local function blip_for(rec)
  if not config.blips or rec.blip then return end
  rec.blip = N.ADD_BLIP_FOR_ENTITY(rec.veh)
  N.SET_BLIP_SPRITE(rec.blip, 225)  -- a car
  N.SET_BLIP_COLOUR(rec.blip, 3)
  N.BEGIN_TEXT_COMMAND_SET_BLIP_NAME("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(rec.name or "Saved car")
  N.END_TEXT_COMMAND_SET_BLIP_NAME(rec.blip)
end
local function drop_blip(rec)
  if rec.blip then N.REMOVE_BLIP(native.ref(rec.blip)) rec.blip = nil end
end

local function apply(v, rec)
  N.SET_VEHICLE_MOD_KIT(v, 0)
  N.SET_VEHICLE_WHEEL_TYPE(v, rec.wheels or 0)
  N.SET_VEHICLE_COLOURS(v, rec.c1 or 0, rec.c2 or 0)
  N.SET_VEHICLE_EXTRA_COLOURS(v, rec.pearl or 0, rec.wheelc or 0)
  if rec.cp then local r, g, b = rec.cp:match("(%d+),(%d+),(%d+)") N.SET_VEHICLE_CUSTOM_PRIMARY_COLOUR(v, tonumber(r), tonumber(g), tonumber(b)) end
  if rec.cs then local r, g, b = rec.cs:match("(%d+),(%d+),(%d+)") N.SET_VEHICLE_CUSTOM_SECONDARY_COLOUR(v, tonumber(r), tonumber(g), tonumber(b)) end
  for slot, m in (rec.mods or ""):gmatch("(%d+):(%-?%d+)") do N.SET_VEHICLE_MOD(v, tonumber(slot), tonumber(m), false) end
  for slot in (rec.toggles or ""):gmatch("%d+") do N.TOGGLE_VEHICLE_MOD(v, tonumber(slot), true) end
  for e, s in (rec.extras or ""):gmatch("(%d+):(%d)") do N.SET_VEHICLE_EXTRA(v, tonumber(e), s == "0") end  -- true = off
  if rec.plate and rec.plate ~= "" then N.SET_VEHICLE_NUMBER_PLATE_TEXT(v, rec.plate) end
  N.SET_VEHICLE_NUMBER_PLATE_TEXT_INDEX(v, rec.plate_style or 0)
  N.SET_VEHICLE_WINDOW_TINT(v, rec.tint or 0)
  if (rec.livery or -1) >= 0 then N.SET_VEHICLE_LIVERY(v, rec.livery) end
  N.SET_VEHICLE_DIRT_LEVEL(v, rec.dirt or 0.0)
end

local function spawn(rec)
  local model = rec.model
  if not (Nb.IS_MODEL_IN_CDIMAGE(model) and Nb.IS_MODEL_A_VEHICLE(model)) then return false end
  N.REQUEST_MODEL(model)
  local t0 = game.time()
  while not Nb.HAS_MODEL_LOADED(model) do
    if game.time() - t0 > 5000 then return false end
    wait(0)
  end
  local v = N.CREATE_VEHICLE(model, rec.x, rec.y, rec.z, rec.h, false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
  if v == 0 then return false end
  N.SET_ENTITY_AS_MISSION_ENTITY(v, true, true)
  N.SET_VEHICLE_HAS_BEEN_OWNED_BY_PLAYER(v, true)
  N.SET_VEHICLE_ON_GROUND_PROPERLY(v)
  apply(v, rec)
  rec.veh = v
  blip_for(rec)
  return true
end

local function despawn(rec)
  drop_blip(rec)
  if rec.veh and Nb.DOES_ENTITY_EXIST(rec.veh) then
    N.SET_ENTITY_AS_MISSION_ENTITY(rec.veh, true, true)
    N.DELETE_VEHICLE(native.ref(rec.veh))
  end
  rec.veh = nil
end

local function find_saved(v)
  for _, id in ipairs(order) do if cars[id].veh == v then return id end end
  return nil
end

local next_id = 1
for _, id in ipairs(order) do next_id = math.max(next_id, (tonumber(id) or 0) + 1) end

local function save_vehicle(v)
  if find_saved(v) then return find_saved(v) end
  if #order >= config.max_cars then notify("Persistent Vehicles: " .. config.max_cars .. " cars saved already") return nil end
  local id = tostring(next_id)
  next_id = next_id + 1
  local rec = snapshot(v)
  rec.name = Ns.GET_DISPLAY_NAME_FROM_VEHICLE_MODEL(rec.model) or "Car"
  if rec.name ~= "" and Nb.DOES_TEXT_LABEL_EXIST(rec.name) then
    local label = Ns.GET_FILENAME_FOR_AUDIO_CONVERSATION(rec.name)  -- the label's text (PC: GET_LABEL_TEXT)
    if label and label ~= "NULL" and label ~= "" then rec.name = label end
  end
  rec.veh = v
  cars[id] = rec
  order[#order + 1] = id
  N.SET_ENTITY_AS_MISSION_ENTITY(v, true, true)
  N.SET_VEHICLE_HAS_BEEN_OWNED_BY_PLAYER(v, true)
  blip_for(rec)
  save_all()
  notify("Saved: " .. rec.name .. " (" .. #order .. " cars)")
  return id
end

local function forget(id, quiet)
  local rec = cars[id]
  if not rec then return end
  drop_blip(rec)
  if rec.veh and Nb.DOES_ENTITY_EXIST(rec.veh) then
    N.SET_ENTITY_AS_NO_LONGER_NEEDED(native.ref(rec.veh))
  end
  cars[id] = nil
  for i, o in ipairs(order) do if o == id then table.remove(order, i) break end end
  storage.set("car." .. id, nil)
  save_all()
  if not quiet then notify("Forgot: " .. (rec.name or "car")) end
end
P.save_vehicle, P.forget = save_vehicle, forget

local function current_vehicle()
  local p = me()
  if not Nb.IS_PED_IN_ANY_VEHICLE(p, false) then return nil end
  return N.GET_VEHICLE_PED_IS_IN(p, false)
end
local function save_or_forget()
  local v = current_vehicle()
  if not v then notify("Get in a car to save it") return end
  local id = find_saved(v)
  if id then forget(id) else save_vehicle(v) end
end
P.save_or_forget = save_or_forget

--- menu -------------------------------------------------------------------------------------------

local main = Menu.new("Persistent Vehicles", "SAVED CARS")
local function rebuild()
  main:Clear()
  main:Action("Save / forget this car (" .. config.save_key .. ")", function() save_or_forget() rebuild() end)
  for _, id in ipairs(order) do
    local rec = cars[id]
    local sub = Menu.new(rec.name or "Car", "SAVED CAR")
    sub:Action("Set a waypoint to it", function() N.SET_NEW_WAYPOINT(rec.x, rec.y) end)
    sub:Action("Bring it here", function()
      local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 5.0, 0.0)
      rec.x, rec.y, rec.z, rec.h = x, y, z, Nf.GET_ENTITY_HEADING(me())
      despawn(rec)
      save_one(id)
    end)
    sub:Action("Forget it", function() forget(id) rebuild() end)
    main:Submenu(string.format("%s (%s)", rec.name or "Car", rec.plate or ""), sub)
  end
end
P.menus = {main = main}
P.rebuild = rebuild

--- every frame (streaming in and out, positions) --------------------------------------------------

local last_track = 0
local function update()
  local px, py, pz = Nv.GET_ENTITY_COORDS(me(), true)
  local now = game.time()
  local track = now - last_track > 3000
  if track then last_track = now end
  for _, id in ipairs(order) do
    local rec = cars[id]
    if rec then
      local live = rec.veh and Nb.DOES_ENTITY_EXIST(rec.veh)
      if live and Nb.IS_ENTITY_DEAD(rec.veh) then
        notify((rec.name or "A saved car") .. " was destroyed and is no longer saved")
        forget(id, true)
        rebuild()
        return
      end
      if live then
        if track then  -- where it is now, and how it looks (upgrades bought at a garage)
          snapshot(rec.veh, rec)
          save_one(id)
        end
        local d = math.sqrt((rec.x - px) ^ 2 + (rec.y - py) ^ 2)
        if d > config.despawn_distance and current_vehicle() ~= rec.veh then despawn(rec) end
      else
        rec.veh = nil
        local d = math.sqrt((rec.x - px) ^ 2 + (rec.y - py) ^ 2 + (rec.z - pz) ^ 2)
        if d < config.spawn_distance then spawn(rec) end
      end
    end
  end
end

load_all()
rebuild()

function on_stop()  -- turned off or reloaded: take the cars away (they stay saved) so none doubles
  for _, id in ipairs(order) do despawn(cars[id]) end
end

function tick()
  if key.pressed(config.save_key) then save_or_forget() rebuild() end
  local ok, err = pcall(update)
  if not ok then log("update failed: " .. tostring(err)) end
  Menu.Update(config.menu_key, main)
end

log("Persistent Vehicles loaded: " .. #order .. " saved cars; " .. config.menu_key .. " opens the menu")
