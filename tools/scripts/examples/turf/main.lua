-- Turf Wars: take the city's gang territories, an original example mod in the spirit of the
-- popular PC gang and turf war scripts.
--
-- Keys (change them in `config` below; the menu is also in the controller's Mods menu):
--   \   menu: the zones and who holds them, start a war, give up a war
--   /   start a war in the rival zone you are standing in
-- Every zone is a circle on the map in its gang's colour. A war is three waves of the zone's gang,
-- better armed each time; clear them all to take the zone (it turns green). Dying, or running more
-- than twice the zone's size away, loses the war. Your zones pay money every few minutes, and the
-- gang you took one from sometimes comes back for it when you visit: lose that fight and the zone
-- is theirs again. Your zones are remembered (storage).

local Menu = require("menu")
local ui = require("ui")
local T = require("turf_shared")

local config = {
  menu_key = "Backslash", war_key = "Slash",
  waves = 3, income_per_zone = 500, income_minutes = 6,
  counter_chance = 0.25, counter_cooldown_minutes = 10,
}

local GANGS = {
  ballas = {name = "Ballas", colour = 27, models = {"G_M_Y_BALLAEAST_01", "G_M_Y_BALLAORIG_01", "G_M_Y_BALLASOUT_01"}},
  families = {name = "Families", colour = 25, models = {"G_M_Y_FAMCA_01", "G_M_Y_FAMDNF_01", "G_M_Y_FAMFOR_01"}},
  vagos = {name = "Vagos", colour = 5, models = {"G_M_Y_MEXGOON_01", "G_M_Y_MEXGOON_02", "G_M_Y_MEXGOON_03"}},
  lost = {name = "The Lost", colour = 40, models = {"G_M_Y_LOST_01", "G_M_Y_LOST_02", "G_M_Y_LOST_03"}},
}
local ZONES = {
  {id = "grove", name = "Grove Street", gang = "families", x = -108.0, y = -1635.0, z = 32.0, r = 110.0},
  {id = "davis", name = "Davis", gang = "ballas", x = 90.0, y = -1930.0, z = 21.0, r = 130.0},
  {id = "strawberry", name = "Strawberry", gang = "ballas", x = 230.0, y = -1460.0, z = 29.0, r = 110.0},
  {id = "rancho", name = "Rancho", gang = "vagos", x = 470.0, y = -1780.0, z = 28.0, r = 130.0},
  {id = "cypress", name = "Cypress Flats", gang = "vagos", x = 880.0, y = -2140.0, z = 31.0, r = 120.0},
  {id = "elburro", name = "El Burro Heights", gang = "vagos", x = 1310.0, y = -1650.0, z = 52.0, r = 130.0},
  {id = "vinewood", name = "East Vinewood", gang = "lost", x = 980.0, y = -110.0, z = 74.0, r = 90.0},
  {id = "sandy", name = "Sandy Shores", gang = "lost", x = 1700.0, y = 3720.0, z = 34.0, r = 140.0},
  {id = "stab", name = "Stab City", gang = "lost", x = 60.0, y = 3690.0, z = 40.0, r = 130.0},
}
local WEAPONS = {"WEAPON_PISTOL", "WEAPON_MICROSMG", "WEAPON_ASSAULTRIFLE"}
local YOU_COLOUR = 2

local owned = {}  -- zone id -> true
for id in (storage.get("owned", "") or ""):gmatch("[^,]+") do owned[id] = true end
local war = nil   -- {zone, wave, enemies = {peds}, next_wave_at, defence}
local state = {last_income = game.time(), last_counter = -1e9, inside = nil}
T.zones, T.owned, T.config, T.state = ZONES, owned, config, state
T.war = function() return war end

local function me() return N.PLAYER_PED_ID() end
local function notify(text)
  N.BEGIN_TEXT_COMMAND_THEFEED_POST("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(text)
  N.END_TEXT_COMMAND_THEFEED_POST_TICKER(false, false)
end
local function save_owned()
  local ids = {}
  for _, z in ipairs(ZONES) do if owned[z.id] then ids[#ids + 1] = z.id end end
  T.saved = table.concat(ids, ",")  -- (what the test checks: storage belongs to whichever script calls)
  storage.set("owned", T.saved)
end
local function holder(z) return owned[z.id] and "you" or z.gang end
local function zone_at(x, y)
  for _, z in ipairs(ZONES) do
    if (x - z.x) ^ 2 + (y - z.y) ^ 2 < z.r * z.r then return z end
  end
  return nil
end

--- money ------------------------------------------------------------------------------------------

local CHARACTERS = {[0x0D7114C9] = 0, [0x9B22DBAF] = 1, [0x9B810FA2] = 2}  -- Michael, Franklin, Trevor
local function cash_stat()
  local c = CHARACTERS[N.GET_ENTITY_MODEL(me()) & 0xFFFFFFFF]
  return c and joaat("SP" .. c .. "_TOTAL_CASH") or nil
end
local function add_cash(amount)
  local stat = cash_stat()
  if not stat then return false end
  local r = native.ref()
  N.STAT_GET_INT(stat, r, -1)
  N.STAT_SET_INT(stat, math.max(0, r:int() + amount), true)
  return true
end
local function pay()
  local n = 0
  for _ in pairs(owned) do n = n + 1 end
  if n == 0 then return 0 end
  local amount = n * config.income_per_zone
  if add_cash(amount) then notify(string.format("Turf Wars: your %d zone%s paid $%d", n, n > 1 and "s" or "", amount)) end
  return amount
end
T.pay, T.cash_stat = pay, cash_stat

--- blips ------------------------------------------------------------------------------------------

local blips = {}
local function draw_blips()
  for _, z in ipairs(ZONES) do
    if not blips[z.id] then
      blips[z.id] = N.ADD_BLIP_FOR_RADIUS(z.x, z.y, z.z, z.r)
      N.SET_BLIP_ALPHA(blips[z.id], 90)
    end
    N.SET_BLIP_COLOUR(blips[z.id], owned[z.id] and YOU_COLOUR or GANGS[z.gang].colour)
  end
end
local function remove_blips()
  for id, b in pairs(blips) do N.REMOVE_BLIP(native.ref(b)) blips[id] = nil end
end

--- wars -------------------------------------------------------------------------------------------

local enemy_group
local function enemy_relationship()
  if not enemy_group then
    local ref = native.ref()
    N.ADD_RELATIONSHIP_GROUP("TURF_ENEMY", ref)
    enemy_group = ref:int()
  end
  local mine = N.GET_PED_RELATIONSHIP_GROUP_HASH(me())
  N.SET_RELATIONSHIP_BETWEEN_GROUPS(5, mine, enemy_group)
  N.SET_RELATIONSHIP_BETWEEN_GROUPS(5, enemy_group, mine)
  return enemy_group
end

local function ground_z(x, y, z)
  local r = native.ref()
  if Nb.GET_GROUND_Z_FOR_3D_COORD(x, y, z + 60.0, r, false) then return r:float() end
  return z
end

local function spawn_wave(z, wave)
  local gang = GANGS[z.gang]
  local group = enemy_relationship()
  local px, py, pz = Nv.GET_ENTITY_COORDS(me(), true)
  local count = 3 + wave
  local weapon = joaat(WEAPONS[math.min(wave, #WEAPONS)])
  local peds = {}
  for i = 1, count do
    local model = joaat(gang.models[(i - 1) % #gang.models + 1])
    N.REQUEST_MODEL(model)
    local t0 = game.time()
    while not Nb.HAS_MODEL_LOADED(model) and game.time() - t0 < 15000 do wait(0) end
    local a = (i / count) * 2 * math.pi + math.random() * 0.6
    local d = 35.0 + math.random() * 20.0
    local x, y = px + math.cos(a) * d, py + math.sin(a) * d
    local ped = N.CREATE_PED(4, model, x, y, ground_z(x, y, pz), 0.0, true, false)
    N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
    if ped ~= 0 then
      N.SET_PED_RELATIONSHIP_GROUP_HASH(ped, group)
      N.GIVE_WEAPON_TO_PED(ped, weapon, 500, false, true)
      N.SET_PED_ARMOUR(ped, 25 * wave)
      N.SET_PED_ACCURACY(ped, 20 + 10 * wave)
      N.SET_PED_COMBAT_ABILITY(ped, math.min(2, wave - 1))
      N.SET_PED_COMBAT_ATTRIBUTES(ped, 46, true)
      N.SET_PED_KEEP_TASK(ped, true)
      N.TASK_COMBAT_PED(ped, me(), 0, 16)
      local b = N.ADD_BLIP_FOR_ENTITY(ped)
      N.SET_BLIP_COLOUR(b, 1)
      N.SET_BLIP_SCALE(b, 0.7)
      peds[#peds + 1] = {ped = ped, blip = b}
    end
  end
  return peds
end

local function release(e)
  if e.blip then N.REMOVE_BLIP(native.ref(e.blip)) e.blip = nil end
  if Nb.DOES_ENTITY_EXIST(e.ped) then N.SET_PED_AS_NO_LONGER_NEEDED(native.ref(e.ped)) end
end

local rebuild  -- the menu (below)
local function end_war(won)
  if not war then return end
  local z = war.zone
  for _, e in ipairs(war.enemies) do release(e) end
  if won then
    owned[z.id] = true
    notify("~g~" .. z.name .. " is yours~s~ (" .. (war.defence and "defended" or "taken from " .. GANGS[z.gang].name) .. ")")
    N.PLAY_SOUND_FRONTEND(-1, "MEDAL_UP", "HUD_MINI_GAME_SOUNDSET", true)
  else
    if war.defence then owned[z.id] = nil end
    notify("~r~War lost:~s~ " .. z.name .. " belongs to " .. GANGS[z.gang].name)
  end
  save_owned()
  war = nil
  draw_blips()
  rebuild()
end
T.end_war = end_war

local function start_war(z, defence)
  if war then notify("A war is on already") return false end
  if not z then notify("Stand in a gang's zone to start a war (the circles on the map)") return false end
  if owned[z.id] and not defence then notify(z.name .. " is yours already") return false end
  war = {zone = z, wave = 0, enemies = {}, next_wave_at = game.time() + 3000, defence = defence}
  notify((defence and ("~r~" .. GANGS[z.gang].name .. " want " .. z.name .. " back!~s~")
    or ("War on " .. GANGS[z.gang].name .. " in " .. z.name)) .. " Hold the zone.")
  return true
end
local function start_here()
  local x, y = Nv.GET_ENTITY_COORDS(me(), true)
  return start_war(zone_at(x, y), false)
end
T.start_war, T.start_here = start_war, start_here

local function update_war()
  local z = war.zone
  local p = me()
  if Nb.IS_ENTITY_DEAD(p) then end_war(false) return end
  local px, py = Nv.GET_ENTITY_COORDS(p, true)
  if (px - z.x) ^ 2 + (py - z.y) ^ 2 > (2 * z.r) ^ 2 then end_war(false) return end
  local alive = 0
  for _, e in ipairs(war.enemies) do
    if e.blip and (not Nb.DOES_ENTITY_EXIST(e.ped) or Nb.IS_ENTITY_DEAD(e.ped)) then release(e) end
    if e.blip then alive = alive + 1 end
  end
  war.alive = alive
  if alive == 0 then
    local waves = war.defence and 1 or config.waves
    if war.wave >= waves then end_war(true) return end
    if game.time() >= war.next_wave_at then
      war.wave = war.wave + 1
      war.enemies = spawn_wave(z, war.wave + (war.defence and 1 or 0))
      war.next_wave_at = math.huge
      if war.wave > 1 then notify("Wave " .. war.wave .. " of " .. waves) end
    elseif war.next_wave_at == math.huge then
      war.next_wave_at = game.time() + 5000
    end
  end
  ui.text(string.format("TURF WAR  %s   wave %d/%d   enemies %d", z.name, math.max(1, war.wave),
    war.defence and 1 or config.waves, alive), 0.5, 0.9, {centre = true, scale = 0.45, outline = true})
end

--- menu -------------------------------------------------------------------------------------------

local main = Menu.new("Turf Wars", "TURF")
function rebuild()
  main:Clear()
  main:Action("Start a war here (" .. config.war_key .. ")", start_here)
  main:Action("Give up the war", function() if war then end_war(false) end end)
  for _, z in ipairs(ZONES) do
    main:Action(string.format("%s: %s", z.name, owned[z.id] and "yours" or GANGS[z.gang].name), function()
      N.SET_NEW_WAYPOINT(z.x, z.y)
      notify("Waypoint set to " .. z.name)
    end)
  end
end
rebuild()
T.menus = {main = main}

--- every frame ------------------------------------------------------------------------------------

local function update()
  draw_blips()
  if war then update_war() return end
  local now = game.time()
  if now - state.last_income > config.income_minutes * 60000 then
    state.last_income = now
    pay()
  end
  -- Coming into one of your zones: sometimes its old gang comes back for it.
  local x, y = Nv.GET_ENTITY_COORDS(me(), true)
  local z = zone_at(x, y)
  if z ~= state.inside then
    state.inside = z
    if z and owned[z.id] and now - state.last_counter > config.counter_cooldown_minutes * 60000
        and math.random() < config.counter_chance then
      state.last_counter = now
      start_war(z, true)
    end
  end
end

function on_stop()  -- turned off or reloaded mid-war: the attackers go back to being ordinary peds
  if war then for _, e in ipairs(war.enemies) do release(e) end war = nil end
  remove_blips()
end

function tick()
  if key.pressed(config.war_key) then start_here() end
  local ok, err = pcall(update)
  if not ok then log("update failed: " .. tostring(err)) end
  Menu.Update(config.menu_key, main)
end

log("Turf Wars loaded: " .. config.menu_key .. " opens the menu")
