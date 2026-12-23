-- Survival Needs: an original example mod in the spirit of the popular PC hunger, thirst and
-- sleep scripts.
--
-- Three bars (bottom right): food, water, energy. They run down with time, faster when you run,
-- swim or fight. F9 opens the menu (change it in `config`; also in the controller's Mods menu):
--   Eat / drink       from what you carry
--   Buy               at a convenience store (24/7, LTD, Rob's: stand inside) or a vending
--                     machine: snacks, sandwiches, water, soda, coffee, energy drinks
--                     or a hot dog / burger stand: burgers, hot dogs
--   Drink the water   standing in a river, lake or the sea: free, but it can make you sick
--   Sleep / nap       on foot, no wanted level: 8 hours (energy full) or 2 hours (a third)
--   Difficulty        easy, normal, hard, survivalist (how fast the needs run down)
-- Below a quarter you are warned and the bar blinks; empty food or water costs health, empty
-- energy slows you down and blurs your view (no sprinting). Sick: food and water run down faster
-- and the world sways until it passes (ten minutes) or you take medicine. A full stomach heals a
-- little; an energy drink lets you sprint faster for a minute. Each character keeps their own
-- needs, saved.

local Menu = require("menu")
local ui = require("ui")
local S = require("survival_shared")

local config = {
  menu_key = "F9",
  minutes_to_empty = {food = 45, water = 30, energy = 60},  -- real minutes from full to empty, at rest (normal)
  show_bars = true,
  sick_chance = 0.4, sick_minutes = 10,
}
local DIFFICULTY = {{"Easy", 2.0}, {"Normal", 1.0}, {"Hard", 0.6}, {"Survivalist", 0.35}}
local SHOPS = {
  {25.7, -1347.3, 29.5}, {-48.5, -1757.5, 29.4}, {1135.8, -982.3, 46.4}, {1163.4, -323.8, 69.2}, {374.0, 326.0, 103.6},
  {-1222.9, -906.9, 12.3}, {-1487.6, -379.1, 40.2}, {-2968.2, 390.9, 15.0}, {2557.4, 382.3, 108.6}, {-3038.9, 585.9, 7.9},
  {-3242.0, 1001.5, 12.8}, {547.4, 2671.7, 42.2}, {1961.5, 3740.7, 32.3}, {2678.9, 3280.7, 55.2}, {1729.2, 6414.1, 35.0},
  {1698.4, 4924.4, 42.1}, {-707.5, -914.3, 19.2}, {1392.6, 3604.7, 35.0}, {-1820.5, 792.5, 138.1},
}
local VENDING = {"prop_vend_soda_01", "prop_vend_soda_02", "prop_vend_coffe_01", "prop_vend_snak_01", "prop_vend_water_01"}
local STANDS = {"prop_hotdogstand_01", "prop_burgerstand_01"}
-- name, price, food, water, energy, where (letters: s store, v vending machine, f food stand)
local GOODS = {
  {"Snack bar", 3, 20, 0, 3, "sv"}, {"Sandwich", 6, 45, 0, 0, "s"}, {"Hot dog", 5, 35, -5, 0, "sf"},
  {"Burger", 8, 55, -5, 0, "f"}, {"Water", 2, 0, 45, 0, "svf"}, {"Soda", 2, 5, 30, 5, "svf"},
  {"Coffee", 3, 0, 15, 30, "sv"}, {"Energy drink", 4, 0, 20, 45, "s"}, {"Medicine", 15, 0, 0, 0, "s"},
}
S.config, S.GOODS, S.SHOPS, S.STANDS, S.DIFFICULTY = config, GOODS, SHOPS, STANDS, DIFFICULTY

local CHARACTERS = {[0x0D7114C9] = 0, [0x9B22DBAF] = 1, [0x9B810FA2] = 2}
local function me() return N.PLAYER_PED_ID() end
local function who() return CHARACTERS[N.GET_ENTITY_MODEL(me()) & 0xFFFFFFFF] or 9 end
local function notify(text)
  N.BEGIN_TEXT_COMMAND_THEFEED_POST("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(text)
  N.END_TEXT_COMMAND_THEFEED_POST_TICKER(false, false)
end

--- needs and pockets, per character -----------------------------------------------------------

local needs, pockets, char = nil, nil, nil
local difficulty = storage.get("difficulty", 2)
S.difficulty = function() return difficulty end
local rebuild_pockets  -- (the "Eat or drink" menu, rebuilt whenever the pockets change)
local function load_char()
  char = who()
  local line = storage.get("needs" .. char, "100,100,100")
  local f, w, e = line:match("([%d.]+),([%d.]+),([%d.]+)")
  local sick = line:match("^[%d.]+,[%d.]+,[%d.]+,([%d.]+)")
  needs = {food = tonumber(f) or 100, water = tonumber(w) or 100, energy = tonumber(e) or 100,
    sick = tonumber(sick or "") or 0}  -- (sick: seconds left)
  pockets = {}
  for name, n in (storage.get("pockets" .. char, "")):gmatch("([^=;]+)=(%d+)") do pockets[name] = tonumber(n) end
  S.needs, S.pockets = needs, pockets
  if rebuild_pockets then rebuild_pockets() end
end
local function save()
  if rebuild_pockets then rebuild_pockets() end
  storage.set("needs" .. char, string.format("%.1f,%.1f,%.1f,%.0f", needs.food, needs.water, needs.energy, needs.sick or 0))
  local parts = {}
  for name, n in pairs(pockets) do if n > 0 then parts[#parts + 1] = name .. "=" .. n end end
  storage.set("pockets" .. char, table.concat(parts, ";"))
end
S.save = save

local function cash_stat() return CHARACTERS[N.GET_ENTITY_MODEL(me()) & 0xFFFFFFFF] and joaat("SP" .. who() .. "_TOTAL_CASH") end
local function cash()
  local stat = cash_stat()
  if not stat then return 1e9 end  -- not one of the three: free
  local r = native.ref()
  N.STAT_GET_INT(stat, r, -1)
  return r:int()
end
local function spend(amount)
  local stat = cash_stat()
  if not stat then return true end
  local have = cash()
  if have < amount then notify("~r~Not enough money~s~") return false end
  N.STAT_SET_INT(stat, have - amount, true)
  return true
end
S.cash = cash

local function clamp(v) return math.max(0.0, math.min(100.0, v)) end
S.state = {weak = false, boost_until = 0, sick_fx = false}
local function cure()
  if (needs.sick or 0) <= 0 then return false end
  needs.sick = 0
  N.STOP_GAMEPLAY_CAM_SHAKING(true)
  S.state.sick_fx = false
  notify("~g~You feel better~s~")
  return true
end
S.cure = cure
local function consume(g)
  local was_food = needs.food
  needs.food, needs.water, needs.energy = clamp(needs.food + g[3]), clamp(needs.water + g[4]), clamp(needs.energy + g[5])
  N.PLAY_SOUND_FRONTEND(-1, "PICK_UP", "HUD_FRONTEND_DEFAULT_SOUNDSET", true)
  local p = me()
  -- A full stomach heals a little; an energy drink, a minute of faster sprinting; medicine cures.
  if g[3] > 0 and was_food < 95 and needs.food >= 95 then
    N.SET_ENTITY_HEALTH(p, math.min(N.GET_ENTITY_MAX_HEALTH(p), N.GET_ENTITY_HEALTH(p) + 15))
    notify("~g~Well fed~s~")
  end
  if g[1] == "Energy drink" then
    S.state.boost_until = game.time() + 60000
    N.SET_RUN_SPRINT_MULTIPLIER_FOR_PLAYER(N.PLAYER_ID(), 1.2)
  end
  if g[1] == "Medicine" then cure() end
  save()
end

--- where you can buy --------------------------------------------------------------------------------

local function at_shop()
  local x, y, z = Nv.GET_ENTITY_COORDS(me(), true)
  for _, s in ipairs(SHOPS) do
    if (s[1] - x) ^ 2 + (s[2] - y) ^ 2 < 15 * 15 and math.abs(s[3] - z) < 5 then return true end
  end
  return false
end
local function at_vending()
  local x, y, z = Nv.GET_ENTITY_COORDS(me(), true)
  for _, m in ipairs(VENDING) do
    if N.GET_CLOSEST_OBJECT_OF_TYPE(x, y, z, 2.5, joaat(m), false, false, false) ~= 0 then return true end
  end
  return false
end
local STAND_HASH = {}
for _, m in ipairs(STANDS) do STAND_HASH[joaat(m) & 0xFFFFFFFF] = true end
local function at_stand()
  local x, y, z = Nv.GET_ENTITY_COORDS(me(), true)
  for _, m in ipairs(STANDS) do
    if N.GET_CLOSEST_OBJECT_OF_TYPE(x, y, z, 4.0, joaat(m), false, false, false) ~= 0 then return true end
  end
  -- (the search can miss a stand: look through the objects nearby)
  for _, o in ipairs(world.objects()) do
    if STAND_HASH[N.GET_ENTITY_MODEL(o) & 0xFFFFFFFF] then
      local ox, oy, oz = Nv.GET_ENTITY_COORDS(o, true)
      if (ox - x) ^ 2 + (oy - y) ^ 2 < 4.0 * 4.0 and math.abs(oz - z) < 3.0 then return true end
    end
  end
  return false
end
S.at_shop, S.at_vending, S.at_stand = at_shop, at_vending, at_stand

local WHERE = {s = "inside a convenience store", v = "at a vending machine", f = "at a hot dog or burger stand"}
local function buy(g, eat_now)
  local ok = (g[6]:find("s") and at_shop()) or (g[6]:find("v") and at_vending()) or (g[6]:find("f") and at_stand())
  if not ok then
    local where = {}
    for c in g[6]:gmatch(".") do where[#where + 1] = WHERE[c] end
    notify("Buy that " .. table.concat(where, " or "))
    return false
  end
  if not spend(g[2]) then return false end
  if eat_now then consume(g) else pockets[g[1]] = (pockets[g[1]] or 0) + 1 save() end
  return true
end
S.buy = buy

local function use(g)
  if (pockets[g[1]] or 0) < 1 then notify("You have no " .. g[1]:lower()) return false end
  pockets[g[1]] = pockets[g[1]] - 1
  consume(g)
  return true
end
S.use = use

-- Standing in a river, lake or the sea: free water, and maybe a bad stomach.
local function drink_water(force)
  local p = me()
  if Nb.IS_PED_IN_ANY_VEHICLE(p, false) or not Nb.IS_ENTITY_IN_WATER(p) then notify("Stand in water to drink it") return false end
  needs.water = clamp(needs.water + 35)
  N.PLAY_SOUND_FRONTEND(-1, "PICK_UP", "HUD_FRONTEND_DEFAULT_SOUNDSET", true)
  local sick = force
  if sick == nil then sick = math.random() < config.sick_chance end
  if sick then
    needs.sick = config.sick_minutes * 60
    notify("~o~That water didn't agree with you~s~ (medicine at a store helps)")
  end
  save()
  return true
end
S.drink_water = drink_water

local function sleep(hours)
  hours = hours or 8
  local p = me()
  if Nb.IS_PED_IN_ANY_VEHICLE(p, false) or N.GET_PLAYER_WANTED_LEVEL(N.PLAYER_ID()) > 0 or Nb.IS_PED_IN_COMBAT(p, 0) then
    notify("You can't sleep now")
    return false
  end
  N.DO_SCREEN_FADE_OUT(1500)
  local t0 = game.time()
  while not Nb.IS_SCREEN_FADED_OUT() and game.time() - t0 < 3000 do wait(0) end
  N.ADD_TO_CLOCK_TIME(hours, 0, 0)
  needs.energy = hours >= 8 and 100.0 or clamp(needs.energy + 100.0 * hours / 6)
  S.state.weak = needs.energy <= 0
  N.SET_PED_MOVE_RATE_OVERRIDE(p, 1.0)
  needs.food, needs.water = clamp(needs.food - 15 * hours / 8), clamp(needs.water - 20 * hours / 8)
  if hours >= 8 then N.SET_ENTITY_HEALTH(p, N.GET_ENTITY_MAX_HEALTH(p)) end
  save()
  wait(1500)
  N.DO_SCREEN_FADE_IN(1500)
  notify(hours >= 8 and "You slept 8 hours" or string.format("You napped %d hours", hours))
  return true
end
S.sleep = sleep

load_char()  -- (before the menus: the "Eat or drink" menu lists the pockets)

--- menu -------------------------------------------------------------------------------------------

local main = Menu.new("Survival Needs", "FOOD, WATER, SLEEP")
local pocket_menu = Menu.new("Eat or drink", "WHAT YOU CARRY")
local shop_menu = Menu.new("Buy", "STORES AND VENDING MACHINES")
function rebuild_pockets()
  pocket_menu:Clear()
  local any = false
  for _, g in ipairs(GOODS) do
    local n = pockets[g[1]] or 0
    if n > 0 then
      any = true
      pocket_menu:Action(string.format("%s (%d)", g[1], n), function() use(g) end)
    end
  end
  if not any then pocket_menu:Action("(nothing: buy some at a store)", function() end) end
end
for _, g in ipairs(GOODS) do
  if g[1] ~= "Medicine" then shop_menu:Action(string.format("%s  $%d  (have now)", g[1], g[2]), function() buy(g, true) end) end
  shop_menu:Action(string.format("%s  $%d  (to carry)", g[1], g[2]), function() buy(g, false) end)
end
main:Submenu("Eat or drink", pocket_menu)
main:Submenu("Buy (store or vending machine)", shop_menu)
main:Action("Drink the water (standing in it)", function() drink_water() end)
main:Action("Sleep (8 hours)", function() Menu.Close() sleep() end)
main:Action("Nap (2 hours)", function() Menu.Close() sleep(2) end)
local diff_names = {}
for i, d in ipairs(DIFFICULTY) do diff_names[i] = d[1] end
main:List("Difficulty", diff_names, difficulty, function(_, i) difficulty = i storage.set("difficulty", i) end)
S.set_difficulty = function(i) difficulty = i storage.set("difficulty", i) end
main:Toggle("Show the bars", config.show_bars, function(v) config.show_bars = v end)
S.menus = {main = main, shop = shop_menu, pockets = pocket_menu}
rebuild_pockets()

--- every frame ------------------------------------------------------------------------------------

local last, last_save, warned, hurt_at = nil, 0, {}, 0
local function update()
  local p = me()
  if who() ~= char then load_char() end
  local t = game.time()
  local dt = math.min(1.0, (t - (last or t)) / 1000.0)
  last = t
  if Nb.IS_ENTITY_DEAD(p) then
    needs.food, needs.water, needs.energy = math.max(needs.food, 70), math.max(needs.water, 70), math.max(needs.energy, 70)
    return
  end
  if not Nb.IS_SCREEN_FADED_IN() or Nb.IS_PLAYER_SWITCH_IN_PROGRESS() then return end
  local effort = 1.0
  if Nb.IS_PED_SPRINTING(p) then effort = 3.0 elseif Nb.IS_PED_RUNNING(p) then effort = 2.0 end
  if Nb.IS_PED_SWIMMING(p) then effort = 2.5 end
  if Nb.IS_PED_IN_COMBAT(p, 0) or Nb.IS_PED_SHOOTING(p) then effort = math.max(effort, 1.5) end
  local m, scale = config.minutes_to_empty, DIFFICULTY[difficulty] and DIFFICULTY[difficulty][2] or 1.0
  local sick = (needs.sick or 0) > 0 and 1.5 or 1.0
  needs.food = clamp(needs.food - dt * effort * sick * 100.0 / (m.food * scale * 60.0))
  needs.water = clamp(needs.water - dt * effort * sick * 100.0 / (m.water * scale * 60.0))
  needs.energy = clamp(needs.energy - dt * (0.5 + effort * 0.5) * 100.0 / (m.energy * scale * 60.0))
  -- Sick: the world sways until it passes.
  if (needs.sick or 0) > 0 then
    needs.sick = needs.sick - dt
    if not S.state.sick_fx then S.state.sick_fx = true N.SHAKE_GAMEPLAY_CAM("DRUNK_SHAKE", 0.6) end
    if needs.sick <= 0 then cure() end
  end
  if S.state.boost_until > 0 and t > S.state.boost_until then
    S.state.boost_until = 0
    N.SET_RUN_SPRINT_MULTIPLIER_FOR_PLAYER(N.PLAYER_ID(), 1.0)
  end
  -- Warnings, once each time a need drops below a quarter.
  for k, text in pairs({food = "You're hungry", water = "You're thirsty", energy = "You're tired"}) do
    if needs[k] < 25 and not warned[k] then warned[k] = true notify("~o~" .. text .. "~s~") end
    if needs[k] > 30 then warned[k] = false end
  end
  -- Empty: health drains (food, water), weak (energy).
  if (needs.food <= 0 or needs.water <= 0) and t - hurt_at > 3000 then
    hurt_at = t
    local h = N.GET_ENTITY_HEALTH(p)
    if h > 101 then N.SET_ENTITY_HEALTH(p, h - 4) end
  end
  local weak = needs.energy <= 0
  if weak ~= S.state.weak then
    if weak then N.SET_TIMECYCLE_MODIFIER("hud_def_blur") else N.CLEAR_TIMECYCLE_MODIFIER() N.SET_PED_MOVE_RATE_OVERRIDE(p, 1.0) end
  end
  S.state.weak = weak
  if weak then
    N.DISABLE_CONTROL_ACTION(0, 21, true)  -- sprint
    N.SET_PED_MOVE_RATE_OVERRIDE(p, 0.8)
  end
  if t - last_save > 30000 then last_save = t save() end
end

local function draw()
  if not config.show_bars or not needs then return end
  local x, y = 0.83, 0.80
  -- Below a quarter a bar blinks red.
  local blink = (game.time() // 400) % 2 == 0
  local function col(v, c) if v < 25 and blink then return {220, 50, 50, 240} end return c end
  ui.bar("FOOD", needs.food / 100, x, y, {width = 0.14, colour = col(needs.food, {230, 160, 40, 230})})
  ui.bar("WATER", needs.water / 100, x, y + 0.045, {width = 0.14, colour = col(needs.water, {60, 150, 230, 230})})
  ui.bar("ENERGY", needs.energy / 100, x, y + 0.09, {width = 0.14, colour = col(needs.energy, {120, 200, 90, 230})})
  if (needs.sick or 0) > 0 then ui.text("SICK", x - 0.07, y + 0.125, {scale = 0.4, colour = {150, 220, 80, 255}}) end
end

function on_stop()
  if needs then save() end
  N.SET_PED_MOVE_RATE_OVERRIDE(me(), 1.0)
  N.SET_RUN_SPRINT_MULTIPLIER_FOR_PLAYER(N.PLAYER_ID(), 1.0)
  if S.state.sick_fx then N.STOP_GAMEPLAY_CAM_SHAKING(true) end
  if S.state.weak then N.CLEAR_TIMECYCLE_MODIFIER() end
end


function tick()
  local ok, err = pcall(update)
  if not ok then log("update failed: " .. tostring(err)) end
  if not Nb.IS_HUD_HIDDEN() and not Nb.IS_PAUSE_MENU_ACTIVE() then draw() end
  Menu.Update(config.menu_key, main)
end

log("Survival Needs loaded: " .. config.menu_key .. " opens the menu")
