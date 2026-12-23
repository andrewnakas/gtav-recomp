-- Car Dealer: an original example mod in the spirit of the popular PC dealership and garage
-- scripts.
--
-- F11 opens the menu (change it in `config`; also in the controller's Mods menu):
--   Showroom (at the dealership in Pillbox Hill, the yellow car blip): pick a class and a car,
--     test drive it for a minute, buy it outright, or on finance (a fifth down, the rest in
--     payments every ten minutes; miss two and it's repossessed). It waits outside with your plate.
--     Today's deal: one car a quarter off, a different one each game day.
--   Tuning (at the dealership, in a car): resprays, pearl, wheel colour, window tint, plate style,
--     engine, brakes, gearbox, suspension, armour, turbo, xenons. Try them on for free; pay for
--     what you keep (leave without paying and it goes back as it was).
--   Sell this car: at the dealership, in the driver's seat: 40% of its price, less for damage,
--     more for its upgrades (cars not on the list: by class).
--   Garage: every car you own, with its colours, upgrades and plate. Deliver one to the nearest
--     road (it gets a blip), store the one you drive, insure it (a wrecked insured car comes back
--     for a $1000 claim; an uninsured one is gone). Up to 12.
-- Money is your character's (this changes your save, as buying anything would). Five showroom
-- cars stand in the dealership while you are near.

local Menu = require("menu")
local D = require("dealer_shared")

local config = {menu_key = "F11", test_drive_seconds = 60, sell_share = 0.4, max_garage = 12, down_share = 0.2,
  finance_markup = 0.1, payment_share = 0.1, payment_minutes = 10, missed_limit = 2, insure_share = 0.08,
  claim = 1000, deal_off = 0.25}
local DEALER = {x = -56.8, y = -1096.6, z = 26.4, radius = 35.0}
local LOT = {x = -56.8, y = -1109.9, z = 26.4, h = 71.0}       -- where bought cars wait (the forecourt)
local DISPLAY = {{-47.6, -1101.3, 26.4, 30.0}, {-42.3, -1095.9, 26.4, 120.0}, {-37.2, -1102.6, 26.4, 300.0},
  {-49.7, -1094.0, 26.4, 210.0}, {-45.0, -1091.8, 26.4, 160.0}}
local CATALOGUE = {
  {"Super", {{"ADDER", 1000000}, {"ENTITYXF", 795000}, {"CHEETAH", 650000}, {"INFERNUS", 440000}, {"VACCA", 240000},
    {"BULLET", 155000}, {"VOLTIC", 150000}}},
  {"Sports", {{"CARBONIZZARE", 195000}, {"COQUETTE", 138000}, {"BANSHEE", 105000}, {"FELTZER2", 145000},
    {"RAPIDGT", 132000}, {"NINEF", 120000}, {"SURANO", 110000}, {"ELEGY2", 95000}, {"SULTAN", 12000}}},
  {"Muscle", {{"DOMINATOR", 35000}, {"GAUNTLET", 32000}, {"VIGERO", 21000}, {"PHOENIX", 25000}, {"BUFFALO", 35000}}},
  {"SUVs", {{"BALLER", 90000}, {"CAVALCADE", 60000}, {"GRANGER", 35000}, {"LANDSTALKER", 58000},
    {"SERRANO", 60000}}},
  {"Sedans and coupes", {{"SCHAFTER2", 65000}, {"TAILGATER", 55000}, {"FELON", 90000}, {"ORACLE", 80000},
    {"ZION", 60000}, {"STANIER", 10000}, {"PRIMO", 9000}, {"ASEA", 12000}}},
  {"Compacts", {{"BLISTA", 16000}, {"ISSI2", 18000}, {"DILETTANTE", 25000}}},
  {"Off-road and vans", {{"SANDKING", 45000}, {"REBEL", 22000}, {"BISON", 30000}, {"BODHI2", 25000}}},
  {"Motorcycles", {{"BATI", 15000}, {"AKUMA", 9000}, {"CARBONRS", 40000}, {"DOUBLE", 12000}, {"PCJ", 9000},
    {"SANCHEZ", 8000}, {"FAGGIO2", 4000}}},
}
local CLASS_PRICE = {[0] = 12000, 15000, 40000, 25000, 30000, 80000, 100000, 400000, 10000, 30000, 30000, 20000, 25000, 500}
local PRICE, ALL = {}, {}
for _, c in ipairs(CATALOGUE) do
  for _, m in ipairs(c[2]) do PRICE[joaat(m[1]) & 0xFFFFFFFF] = m[2] ALL[#ALL + 1] = m end
end
-- Tuning: the parts (vehicle mod slots), what a level costs, and the paint chart.
local PARTS = {{slot = 11, name = "Engine", cost = 8000}, {slot = 12, name = "Brakes", cost = 5000},
  {slot = 13, name = "Gearbox", cost = 7000}, {slot = 15, name = "Suspension", cost = 4000},
  {slot = 16, name = "Armour", cost = 10000}}
local TOGGLES = {{slot = 18, name = "Turbo", cost = 15000}, {slot = 22, name = "Xenon lights", cost = 2000}}
local PAINT = {{"Black", 0}, {"Graphite", 1}, {"Silver", 4}, {"Matte black", 12}, {"Red", 27}, {"Torino red", 28},
  {"Orange", 38}, {"Dark green", 49}, {"Lime", 55}, {"Blue", 64}, {"Ultra blue", 70}, {"Yellow", 88},
  {"Brown", 96}, {"White", 111}, {"Chrome", 120}, {"Hot pink", 135}, {"Purple", 145}}
local TINTS = {"None", "Pure black", "Dark smoke", "Light smoke", "Stock", "Limo"}
local PLATES = {"Blue on white", "Yellow on black", "Yellow on blue", "Blue on white 2", "Blue on white 3", "Yankton"}
local PAINT_COST, PEARL_COST, WHEEL_COST, TINT_COST, PLATE_COST = 1000, 750, 500, 400, 200
D.CATALOGUE, D.config, D.DEALER, D.LOT, D.PARTS, D.TOGGLES, D.PAINT = CATALOGUE, config, DEALER, LOT, PARTS, TOGGLES, PAINT

local function me() return N.PLAYER_PED_ID() end
local function notify(text)
  N.BEGIN_TEXT_COMMAND_THEFEED_POST("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(text)
  N.END_TEXT_COMMAND_THEFEED_POST_TICKER(false, false)
end
local function car_name(model) return Ns.GET_DISPLAY_NAME_FROM_VEHICLE_MODEL(model) end
-- The plate as stored: no padding spaces, no separators.
local function plate_of(v)
  local p = (Ns.GET_VEHICLE_NUMBER_PLATE_TEXT(v) or ""):gsub("[,;/:]", ""):gsub("^%s+", ""):gsub("%s+$", "")
  return p
end
local function money(n) return string.format("$%d", n) end

local CHARACTERS = {[0x0D7114C9] = 0, [0x9B22DBAF] = 1, [0x9B810FA2] = 2}
local function char() return CHARACTERS[N.GET_ENTITY_MODEL(me()) & 0xFFFFFFFF] end
local function cash()
  local c = char()
  if not c then return 0 end
  local r = native.ref()
  N.STAT_GET_INT(joaat("SP" .. c .. "_TOTAL_CASH"), r, -1)
  return r:int()
end
local function add_cash(n)
  local c = char()
  if not c then return false end
  N.STAT_SET_INT(joaat("SP" .. c .. "_TOTAL_CASH"), cash() + n, true)
  return true
end
D.cash, D.add_cash = cash, add_cash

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
local function near_dealer(r)
  local x, y = Nv.GET_ENTITY_COORDS(me(), true)
  return (x - DEALER.x) ^ 2 + (y - DEALER.y) ^ 2 < (r or DEALER.radius) ^ 2
end
D.near_dealer = near_dealer
local function list_price(model) return PRICE[model & 0xFFFFFFFF] end

--- today's deal -----------------------------------------------------------------------------------

local function deal()
  local day = N.GET_CLOCK_DAY_OF_MONTH() + 31 * N.GET_CLOCK_MONTH()
  local m = ALL[(day * 7) % #ALL + 1]
  return m[1], math.floor(m[2] * (1 - config.deal_off) / 100 + 0.5) * 100
end
D.deal = deal

--- the garage -------------------------------------------------------------------------------------
-- A car, one line each in storage: model, primary, secondary, pearl, wheel colour, plate, mods
-- ("slot:level/..."), tint, plate style, flags (i insured, w wrecked), money owed, missed payments.

local garage = {}
D.garage = garage
local function encode_mods(mods)
  local parts = {}
  for slot, lvl in pairs(mods or {}) do parts[#parts + 1] = slot .. ":" .. lvl end
  table.sort(parts)
  return table.concat(parts, "/")
end
local function save_garage()
  local lines = {}
  for i, c in ipairs(garage) do
    lines[i] = table.concat({c.model, c.p or 0, c.s or 0, c.pearl or 0, c.wheel or 0, c.plate or "", encode_mods(c.mods),
      c.tint or -1, c.pstyle or 0, (c.insured and "i" or "") .. (c.wrecked and "w" or ""), c.owed or 0, c.missed or 0}, ",")
  end
  D.saved = table.concat(lines, ";")
  storage.set("garage" .. (char() or 9), D.saved)
  if D.rebuild_garage then D.rebuild_garage() end
end
local function load_garage(text)
  for i = #garage, 1, -1 do garage[i] = nil end
  for line in (text or storage.get("garage" .. (char() or 9), "")):gmatch("[^;]+") do
    local f = {}
    for v in (line .. ","):gmatch("([^,]*),") do f[#f + 1] = v end
    if tonumber(f[1]) then
      local c = {model = tonumber(f[1]), p = tonumber(f[2]) or 0, s = tonumber(f[3]) or 0, pearl = tonumber(f[4]) or 0,
        wheel = tonumber(f[5]) or 0, plate = f[6] or "", mods = {}, tint = tonumber(f[8] or "") or -1,
        pstyle = tonumber(f[9] or "") or 0, insured = (f[10] or ""):find("i") ~= nil,
        wrecked = (f[10] or ""):find("w") ~= nil, owed = tonumber(f[11] or "") or 0, missed = tonumber(f[12] or "") or 0}
      for slot, lvl in (f[7] or ""):gmatch("(%d+):(%d+)") do c.mods[tonumber(slot)] = tonumber(lvl) end
      garage[#garage + 1] = c
    end
  end
end
D.load_garage = load_garage

-- Mods: level 0 = stock, n = the game's mod n - 1; turbo and xenons are 0/1.
local function read_mods(v)
  local mods = {}
  for _, part in ipairs(PARTS) do
    local lvl = N.GET_VEHICLE_MOD(v, part.slot) + 1
    if lvl > 0 then mods[part.slot] = lvl end
  end
  for _, t in ipairs(TOGGLES) do if Nb.IS_TOGGLE_MOD_ON(v, t.slot) then mods[t.slot] = 1 end end
  return mods
end
local function apply_mods(v, c)
  N.SET_VEHICLE_MOD_KIT(v, 0)
  for _, part in ipairs(PARTS) do N.SET_VEHICLE_MOD(v, part.slot, (c.mods[part.slot] or 0) - 1, false) end
  for _, t in ipairs(TOGGLES) do N.TOGGLE_VEHICLE_MOD(v, t.slot, (c.mods[t.slot] or 0) > 0) end
  if (c.tint or -1) >= 0 then N.SET_VEHICLE_WINDOW_TINT(v, c.tint) end
  N.SET_VEHICLE_NUMBER_PLATE_TEXT_INDEX(v, c.pstyle or 0)
end
local function snapshot(v)
  local p, s, pearl, wheel = native.ref(), native.ref(), native.ref(), native.ref()
  N.GET_VEHICLE_COLOURS(v, p, s)
  N.GET_VEHICLE_EXTRA_COLOURS(v, pearl, wheel)
  return {model = N.GET_ENTITY_MODEL(v), p = p:int(), s = s:int(), pearl = pearl:int(), wheel = wheel:int(),
    plate = plate_of(v), mods = read_mods(v), tint = N.GET_VEHICLE_WINDOW_TINT(v),
    pstyle = N.GET_VEHICLE_NUMBER_PLATE_TEXT_INDEX(v)}
end
local function spawn(c, x, y, z, h)
  if not load_model(c.model) then return nil end
  local v = N.CREATE_VEHICLE(c.model, x, y, z, h, false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(c.model)
  if v == 0 then return nil end
  N.SET_VEHICLE_ON_GROUND_PROPERLY(v)
  if c.p then
    N.SET_VEHICLE_COLOURS(v, c.p, c.s)
    N.SET_VEHICLE_EXTRA_COLOURS(v, c.pearl, c.wheel)
  end
  if c.mods then apply_mods(v, c) end
  if c.plate and c.plate ~= "" then N.SET_VEHICLE_NUMBER_PLATE_TEXT(v, c.plate) end
  return v
end
local function find_owned(v)
  local model, plate = N.GET_ENTITY_MODEL(v), plate_of(v)
  for i, c in ipairs(garage) do if c.model == model and c.plate == plate then return i, c end end
  return nil
end
D.find_owned = function(v) return (find_owned(v)) end

-- Cars of yours out in the world: a blip each, and a watch for wrecks.
local out = {}  -- {vehicle, blip}
D.out = out
local function track(v)
  local b = N.ADD_BLIP_FOR_ENTITY(v)
  N.SET_BLIP_SPRITE(b, 225)
  N.SET_BLIP_COLOUR(b, 3)
  N.SET_BLIP_SCALE(b, 0.7)
  N.SET_BLIP_AS_SHORT_RANGE(b, true)
  N.BEGIN_TEXT_COMMAND_SET_BLIP_NAME("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME("Your car")
  N.END_TEXT_COMMAND_SET_BLIP_NAME(b)
  out[#out + 1] = {vehicle = v, blip = b}
end
local function untrack(v)
  for i = #out, 1, -1 do
    if out[i].vehicle == v then N.REMOVE_BLIP(native.ref(out[i].blip)) table.remove(out, i) end
  end
end

local function plate_for()
  local names = {[0] = "MICHAEL", "FRANKLIN", "TREVOR"}
  return (names[char()] or "OWNED"):sub(1, 5) .. string.format("%03d", math.random(0, 999))
end

local function buy(model_name, price, finance)
  if not near_dealer() then notify("Buy at the dealership (the car blip)") return nil end
  if #garage >= config.max_garage then notify("Your garage is full (" .. config.max_garage .. ")") return nil end
  local deal_name, deal_price = deal()
  if model_name == deal_name then price = math.min(price, deal_price) end
  local pay = finance and math.floor(price * config.down_share) or price
  if cash() < pay then notify("~r~Not enough money~s~ (" .. money(pay) .. ")") return nil end
  local model = joaat(model_name)
  local c = {model = model, plate = plate_for()}
  local v = spawn(c, LOT.x, LOT.y, LOT.z, LOT.h)
  if not v then notify("That car isn't in this game") return nil end
  add_cash(-pay)
  local snap = snapshot(v)
  if finance then snap.owed = math.floor((price - pay) * (1 + config.finance_markup)) snap.missed = 0 end
  garage[#garage + 1] = snap
  save_garage()
  track(v)
  N.PLAY_SOUND_FRONTEND(-1, "PROPERTY_PURCHASE", "HUD_AWARDS", true)
  if finance then
    notify(string.format("You bought a %s: ~g~%s~s~ down, %s to pay off. It's waiting outside.", car_name(model),
      money(pay), money(snap.owed)))
  else
    notify(string.format("You bought a %s for ~g~%s~s~. It's waiting outside.", car_name(model), money(price)))
  end
  return v
end
D.buy = buy

local function upgrades_value(c)
  local v = 0
  for _, part in ipairs(PARTS) do v = v + (c.mods[part.slot] or 0) * part.cost end
  for _, t in ipairs(TOGGLES) do v = v + (c.mods[t.slot] or 0) * t.cost end
  return v
end
local function price_of(v)
  local model = N.GET_ENTITY_MODEL(v) & 0xFFFFFFFF
  return PRICE[model] or CLASS_PRICE[N.GET_VEHICLE_CLASS(v)] or 10000
end
local function sell_current()
  local p = me()
  if not near_dealer() then notify("Sell cars at the dealership") return nil end
  if not Nb.IS_PED_IN_ANY_VEHICLE(p, false) then notify("Drive the car you want to sell here") return nil end
  local v = N.GET_VEHICLE_PED_IS_IN(p, false)
  if N.GET_PED_IN_VEHICLE_SEAT(v, -1) ~= p then return nil end
  local health = math.max(0.0, math.min(1.0, Nf.GET_VEHICLE_BODY_HEALTH(v) / 1000.0))
  local value = (price_of(v) + upgrades_value({mods = read_mods(v)}) * 0.5) * config.sell_share * health
  local model = N.GET_ENTITY_MODEL(v)
  -- Sold cars leave the garage too; what's still owed on them is paid off from the sale.
  local i, c = find_owned(v)
  local owed = 0
  if i then
    owed = c.owed or 0
    table.remove(garage, i)
    save_garage()
  end
  value = math.max(math.floor(value + 0.5) - owed, 100)
  untrack(v)
  N.TASK_LEAVE_VEHICLE(p, v, 16)
  wait(1500)
  N.SET_ENTITY_AS_MISSION_ENTITY(v, true, true)
  N.DELETE_VEHICLE(native.ref(v))
  add_cash(value)
  notify(string.format("Sold the %s for ~g~%s~s~%s", car_name(model), money(value),
    owed > 0 and string.format(" (%s owed paid off)", money(owed)) or ""))
  return value
end
D.sell_current = sell_current

local function deliver(i)
  local c = garage[i]
  if not c then return nil end
  if c.wrecked then
    if not c.insured then return nil end
    if cash() < config.claim then notify("~r~The insurance claim is " .. money(config.claim) .. "~s~") return nil end
    add_cash(-config.claim)
    c.wrecked = false
    save_garage()
    notify("Insurance claim paid: " .. money(config.claim))
  end
  local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 8.0, 0.0)
  local pos, h = native.ref(), native.ref()
  if Nb.GET_CLOSEST_VEHICLE_NODE_WITH_HEADING(x, y, z, pos, h, 1, 3.0, 0) then
    local rx, ry, rz = pos:vec()
    if (rx - x) ^ 2 + (ry - y) ^ 2 < 60 * 60 then x, y, z = rx, ry, rz end
  end
  local v = spawn(c, x, y, z, h:float())
  if v then
    track(v)
    notify("Your " .. car_name(c.model) .. " is here")
  end
  return v
end
D.deliver = deliver

local function store_current()
  local p = me()
  if not Nb.IS_PED_IN_ANY_VEHICLE(p, false) then notify("Get in the car to store it") return false end
  local v = N.GET_VEHICLE_PED_IS_IN(p, false)
  local found, old = find_owned(v)
  if not found then notify("You can only store cars you own") return false end
  local snap = snapshot(v)  -- new colours and upgrades kept
  snap.insured, snap.owed, snap.missed = old.insured, old.owed, old.missed
  garage[found] = snap
  save_garage()
  untrack(v)
  N.TASK_LEAVE_VEHICLE(p, v, 16)
  wait(1500)
  N.SET_ENTITY_AS_MISSION_ENTITY(v, true, true)
  N.DELETE_VEHICLE(native.ref(v))
  notify("Stored in your garage")
  return true
end
D.store_current = store_current

local function insure(i)
  local c = garage[i]
  if not c or c.insured then return false end
  local cost = math.floor((list_price(c.model) or 20000) * config.insure_share)
  if cash() < cost then notify("~r~Insurance is " .. money(cost) .. "~s~") return false end
  add_cash(-cost)
  c.insured = true
  save_garage()
  notify(string.format("Your %s is insured (%s)", car_name(c.model), money(cost)))
  return true
end
D.insure = insure

-- Finance payments, every config.payment_minutes: a tenth of what was financed (or what's left).
local function payments()
  local changed = false
  for i = #garage, 1, -1 do
    local c = garage[i]
    if (c.owed or 0) > 0 then
      local due = math.min(c.owed, math.max(500, math.floor((list_price(c.model) or 20000) * config.payment_share)))
      if cash() >= due then
        add_cash(-due)
        c.owed, c.missed = c.owed - due, 0
        notify(string.format("Car payment: %s for the %s%s", money(due), car_name(c.model),
          c.owed == 0 and " ~g~(paid off)~s~" or string.format(" (%s left)", money(c.owed))))
      else
        c.missed = (c.missed or 0) + 1
        if c.missed >= config.missed_limit then
          notify(string.format("~r~Repossessed:~s~ your %s (two payments missed)", car_name(c.model)))
          for _, o in ipairs(out) do
            local v = o.vehicle
            if Nb.DOES_ENTITY_EXIST(v) and N.GET_ENTITY_MODEL(v) == c.model and plate_of(v) == c.plate
              and not Nb.IS_PED_IN_VEHICLE(me(), v, false) then
              untrack(v)
              N.SET_ENTITY_AS_MISSION_ENTITY(v, true, true)
              N.DELETE_VEHICLE(native.ref(v))
              break
            end
          end
          table.remove(garage, i)
        else
          notify(string.format("~r~Missed a car payment~s~ (%s for the %s). Miss another and it's gone.", money(due),
            car_name(c.model)))
        end
      end
      changed = true
    end
  end
  if changed then save_garage() end
end
D.payments = payments

--- tuning -----------------------------------------------------------------------------------------
-- A session: the car as it came in, and what is on it now. The bill is the difference.

local tune = nil  -- {vehicle, was = snapshot}
D.tuning = function() return tune end
local function bill()
  if not tune or not Nb.DOES_ENTITY_EXIST(tune.vehicle) then return 0 end
  local now, was = snapshot(tune.vehicle), tune.was
  local b = 0
  if now.p ~= was.p then b = b + PAINT_COST end
  if now.s ~= was.s then b = b + PAINT_COST end
  if now.pearl ~= was.pearl then b = b + PEARL_COST end
  if now.wheel ~= was.wheel then b = b + WHEEL_COST end
  if now.tint ~= was.tint then b = b + TINT_COST end
  if now.pstyle ~= was.pstyle then b = b + PLATE_COST end
  for _, part in ipairs(PARTS) do
    local a, c = was.mods[part.slot] or 0, now.mods[part.slot] or 0
    if c > a then b = b + (c - a) * part.cost end  -- (taking parts off is free, and pays nothing)
  end
  for _, t in ipairs(TOGGLES) do
    if (now.mods[t.slot] or 0) > (was.mods[t.slot] or 0) then b = b + t.cost end
  end
  return b
end
D.bill = bill
local function undo_tuning(why)
  if not tune then return end
  local v = tune.vehicle
  if Nb.DOES_ENTITY_EXIST(v) then
    local w = tune.was
    N.SET_VEHICLE_COLOURS(v, w.p, w.s)
    N.SET_VEHICLE_EXTRA_COLOURS(v, w.pearl, w.wheel)
    apply_mods(v, w)
  end
  tune = nil
  if why then notify(why) end
end
D.undo_tuning = undo_tuning
local function pay_tuning()
  if not tune then return false end
  local b = bill()
  if cash() < b then notify("~r~Not enough money~s~ for " .. money(b)) return false end
  add_cash(-b)
  local i, old = find_owned(tune.vehicle)
  if i then
    local snap = snapshot(tune.vehicle)
    snap.insured, snap.owed, snap.missed = old.insured, old.owed, old.missed
    garage[i] = snap
    save_garage()
  end
  N.PLAY_SOUND_FRONTEND(-1, "PROPERTY_PURCHASE", "HUD_AWARDS", true)
  notify(b > 0 and ("Tuning paid: ~g~" .. money(b) .. "~s~") or "Nothing changed")
  tune = nil
  return true
end
D.pay_tuning = pay_tuning
-- Set a part: "p"/"s"/"pearl"/"wheel" (paint index into PAINT), "tint", "plate", a mod slot, or a
-- toggle slot (0/1).
local function set_part(what, value)
  if not tune or not Nb.DOES_ENTITY_EXIST(tune.vehicle) then return false end
  local v = tune.vehicle
  N.SET_VEHICLE_MOD_KIT(v, 0)
  if what == "p" or what == "s" then
    local p, s = native.ref(), native.ref()
    N.GET_VEHICLE_COLOURS(v, p, s)
    if what == "p" then N.SET_VEHICLE_COLOURS(v, PAINT[value][2], s:int()) else N.SET_VEHICLE_COLOURS(v, p:int(), PAINT[value][2]) end
  elseif what == "pearl" or what == "wheel" then
    local pe, wh = native.ref(), native.ref()
    N.GET_VEHICLE_EXTRA_COLOURS(v, pe, wh)
    if what == "pearl" then N.SET_VEHICLE_EXTRA_COLOURS(v, PAINT[value][2], wh:int())
    else N.SET_VEHICLE_EXTRA_COLOURS(v, pe:int(), PAINT[value][2]) end
  elseif what == "tint" then N.SET_VEHICLE_WINDOW_TINT(v, value)
  elseif what == "plate" then N.SET_VEHICLE_NUMBER_PLATE_TEXT_INDEX(v, value)
  elseif what == 18 or what == 22 then N.TOGGLE_VEHICLE_MOD(v, what, value > 0)
  else N.SET_VEHICLE_MOD(v, what, value - 1, false) end
  return true
end
D.set_part = set_part

local tune_menu = Menu.new("Tuning", "TRY ON, PAY FOR WHAT YOU KEEP")
tune_menu:Action("Drive a car in to tune it", nil)
local bill_item
local function start_tuning(quiet)
  local p = me()
  local why = (not near_dealer() and "Tuning is at the dealership")
    or (not Nb.IS_PED_IN_ANY_VEHICLE(p, false) and "Drive a car in to tune it") or nil
  if why then
    if not tune then tune_menu:Clear() tune_menu:Action(why, nil) end
    if not quiet then notify(why) end
    return false
  end
  local v = N.GET_VEHICLE_PED_IS_IN(p, false)
  if tune and tune.vehicle ~= v then undo_tuning() end
  N.SET_VEHICLE_MOD_KIT(v, 0)
  tune = tune or {vehicle = v, was = snapshot(v)}
  -- The menu, for this car: only the parts it has levels for.
  tune_menu:Clear()
  local paint_names = {}
  for i, c in ipairs(PAINT) do paint_names[i] = c[1] end
  local function paint_index(id) for i, c in ipairs(PAINT) do if c[2] == id then return i end end return 1 end
  local w = tune.was
  tune_menu:List("Primary colour (" .. money(PAINT_COST) .. ")", paint_names, paint_index(w.p), function(_, i) set_part("p", i) end)
  tune_menu:List("Secondary colour (" .. money(PAINT_COST) .. ")", paint_names, paint_index(w.s), function(_, i) set_part("s", i) end)
  tune_menu:List("Pearl (" .. money(PEARL_COST) .. ")", paint_names, paint_index(w.pearl), function(_, i) set_part("pearl", i) end)
  tune_menu:List("Wheel colour (" .. money(WHEEL_COST) .. ")", paint_names, paint_index(w.wheel), function(_, i) set_part("wheel", i) end)
  tune_menu:List("Window tint (" .. money(TINT_COST) .. ")", TINTS, math.max(0, w.tint) + 1, function(_, i) set_part("tint", i - 1) end)
  tune_menu:List("Plate (" .. money(PLATE_COST) .. ")", PLATES, (w.pstyle or 0) + 1, function(_, i) set_part("plate", i - 1) end)
  for _, part in ipairs(PARTS) do
    local n = N.GET_NUM_VEHICLE_MODS(v, part.slot)
    if n > 0 then
      local levels = {"Stock"}
      for l = 1, n do levels[#levels + 1] = string.format("Level %d (%s)", l, money(l * part.cost)) end
      tune_menu:List(part.name, levels, (w.mods[part.slot] or 0) + 1, function(_, i) set_part(part.slot, i - 1) end)
    end
  end
  for _, t in ipairs(TOGGLES) do
    tune_menu:Toggle(string.format("%s (%s)", t.name, money(t.cost)), (w.mods[t.slot] or 0) > 0,
      function(on) set_part(t.slot, on and 1 or 0) end)
  end
  bill_item = tune_menu:Action("Pay", function() if pay_tuning() then Menu.Close() end end)
  tune_menu:Action("Put it back as it was", function() undo_tuning("Back as it was") Menu.Close() end)
  return true
end
D.start_tuning = start_tuning

--- test drives ------------------------------------------------------------------------------------

local drive = nil  -- {vehicle, ends, x, y, z, h}
D.drive = function() return drive end
local function end_test_drive(why)
  if not drive then return end
  local p = me()
  N.DO_SCREEN_FADE_OUT(500)
  wait(600)
  if Nb.DOES_ENTITY_EXIST(drive.vehicle) then
    N.SET_ENTITY_AS_MISSION_ENTITY(drive.vehicle, true, true)
    N.DELETE_VEHICLE(native.ref(drive.vehicle))
  end
  N.SET_ENTITY_COORDS(p, drive.x, drive.y, drive.z, false, false, false, false)
  drive = nil
  N.DO_SCREEN_FADE_IN(500)
  notify(why or "Test drive over")
end
local function test_drive(model_name)
  if not near_dealer() then notify("Test drives start at the dealership") return nil end
  if drive then end_test_drive() end
  local x, y, z = Nv.GET_ENTITY_COORDS(me(), true)
  local v = spawn({model = joaat(model_name), plate = "TESTDRV"}, LOT.x, LOT.y, LOT.z, LOT.h)
  if not v then notify("That car isn't in this game") return nil end
  N.SET_PED_INTO_VEHICLE(me(), v, -1)
  drive = {vehicle = v, ends = game.time() + config.test_drive_seconds * 1000, x = x, y = y, z = z}
  notify(string.format("Test drive: %d seconds", config.test_drive_seconds))
  return v
end
D.test_drive, D.end_test_drive = test_drive, end_test_drive

--- the showroom -----------------------------------------------------------------------------------

local shown = {}
local function showroom(on)
  if on and #shown == 0 then
    local picks = {(deal())}  -- (today's deal stands first)
    for i = 2, #DISPLAY do
      local c = CATALOGUE[(i - 1) % #CATALOGUE + 1]
      picks[i] = c[2][math.random(#c[2])][1]
    end
    for i, d in ipairs(DISPLAY) do
      local v = spawn({model = joaat(picks[i])}, d[1], d[2], d[3], d[4])
      if v then
        N.SET_VEHICLE_DOORS_LOCKED(v, 2)
        N.FREEZE_ENTITY_POSITION(v, true)
        N.SET_ENTITY_INVINCIBLE(v, true)
        N.SET_ENTITY_AS_MISSION_ENTITY(v, true, true)
        shown[#shown + 1] = v
      end
    end
  elseif not on and #shown > 0 then
    for _, v in ipairs(shown) do
      if Nb.DOES_ENTITY_EXIST(v) then N.DELETE_VEHICLE(native.ref(v)) end
    end
    shown = {}
  end
end
D.shown = function() return shown end

--- menu -------------------------------------------------------------------------------------------

local main = Menu.new("Car Dealer", "BUY, SELL, TUNE, GARAGE")
local shop = Menu.new("Showroom", "AT THE DEALERSHIP")
local deal_menu = Menu.new("Today's deal", "")
local deal_item = shop:Submenu("Today's deal", deal_menu)
local function refresh_deal()
  local name, price = deal()
  deal_item.label = string.format("Today's deal: %s %s", name, money(price))
  deal_menu:Clear()
  deal_menu:Action(string.format("Buy for %s", money(price)), function() if buy(name, price) then Menu.Close() end end)
  deal_menu:Action(string.format("Finance it (%s down)", money(math.floor(price * config.down_share))),
    function() if buy(name, price, true) then Menu.Close() end end)
  deal_menu:Action("Test drive", function() if test_drive(name) then Menu.Close() end end)
end
refresh_deal()
for _, c in ipairs(CATALOGUE) do
  local class = Menu.new(c[1], "PICK A CAR")
  for _, m in ipairs(c[2]) do
    local car = Menu.new(m[1], money(m[2]))
    car:Action(string.format("Buy for %s", money(m[2])), function() if buy(m[1], m[2]) then Menu.Close() end end)
    car:Action(string.format("Finance it (%s down)", money(math.floor(m[2] * config.down_share))),
      function() if buy(m[1], m[2], true) then Menu.Close() end end)
    car:Action("Test drive", function() if test_drive(m[1]) then Menu.Close() end end)
    class:Submenu(string.format("%-14s %s", m[1], money(m[2])), car)
  end
  shop:Submenu(c[1], class)
end
main:Submenu("Showroom", shop)
main:Submenu("Tuning (in your car)", tune_menu)
main:Action("Sell this car", sell_current)
local garage_menu = Menu.new("Garage", "YOUR CARS")
local function rebuild_garage()
  garage_menu:Clear()
  garage_menu:Action("Store the car I'm in", store_current)
  for i, c in ipairs(garage) do
    local sub = Menu.new(car_name(c.model), c.plate)
    if c.wrecked then
      sub:Action(c.insured and string.format("Claim it back (%s)", money(config.claim)) or "Wrecked",
        function() if deliver(i) then Menu.Close() end end)
    else
      sub:Action("Deliver it here", function() deliver(i) Menu.Close() end)
    end
    if c.insured then sub:Action("Insured", nil)
    else
      sub:Action(string.format("Insure it (%s)", money(math.floor((list_price(c.model) or 20000) * config.insure_share))),
        function() insure(i) end)
    end
    if (c.owed or 0) > 0 then sub:Action(string.format("Still owed: %s", money(c.owed)), nil) end
    local tags = (c.wrecked and "  WRECKED" or "") .. ((c.owed or 0) > 0 and "  FINANCE" or "")
    garage_menu:Submenu(string.format("%s (%s)%s", car_name(c.model), c.plate, tags), sub)
  end
end
D.rebuild_garage = rebuild_garage
main:Submenu("Garage", garage_menu)
D.menus = {main = main, shop = shop, garage = garage_menu, tuning = tune_menu}

--- every frame ------------------------------------------------------------------------------------

local blip = N.ADD_BLIP_FOR_COORD(DEALER.x, DEALER.y, DEALER.z)
N.SET_BLIP_SPRITE(blip, 225)
N.SET_BLIP_COLOUR(blip, 5)
N.SET_BLIP_AS_SHORT_RANGE(blip, true)
N.BEGIN_TEXT_COMMAND_SET_BLIP_NAME("STRING")
N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME("Car dealer")
N.END_TEXT_COMMAND_SET_BLIP_NAME(blip)

local garage_char, last_check, pay_at, deal_day = nil, 0, 0, nil
local function update()
  if char() ~= garage_char then garage_char = char() load_garage() rebuild_garage() end
  local t = game.time()
  if t - last_check > 1000 then
    last_check = t
    showroom(near_dealer(120.0))
    -- A new game day: a new deal.
    local day = N.GET_CLOCK_DAY_OF_MONTH()
    if day ~= deal_day then deal_day = day refresh_deal() end
    -- Your cars out there: wrecked ones are written off (or wait for an insurance claim).
    for k = #out, 1, -1 do
      local v = out[k].vehicle
      if not Nb.DOES_ENTITY_EXIST(v) then
        untrack(v)
      elseif Nb.IS_ENTITY_DEAD(v) then
        local i, c = find_owned(v)
        untrack(v)
        if i then
          if c.insured then
            c.wrecked = true
            notify(string.format("Your %s is wrecked. The insurance will replace it (%s claim).", car_name(c.model),
              money(config.claim)))
          else
            table.remove(garage, i)
            notify(string.format("~r~Your %s is wrecked~s~, and it wasn't insured.", car_name(c.model)))
          end
          save_garage()
        end
      end
    end
    -- Tuning only at the dealer, and only in the car being tuned.
    if tune and (not near_dealer(DEALER.radius + 20.0) or not Nb.IS_PED_IN_VEHICLE(me(), tune.vehicle, false)) then
      undo_tuning(bill() > 0 and "You left without paying: the car is back as it was" or nil)
    end
    if pay_at == 0 then pay_at = t + config.payment_minutes * 60000
    elseif t >= pay_at then pay_at = t + config.payment_minutes * 60000 payments() end
  end
  if tune and bill_item then bill_item.label = "Pay " .. money(bill()) end
  if drive then
    local left = (drive.ends - t) / 1000
    if left <= 0 or not Nb.DOES_ENTITY_EXIST(drive.vehicle) or Nb.IS_ENTITY_DEAD(me()) then end_test_drive()
    elseif not Nb.IS_PED_IN_VEHICLE(me(), drive.vehicle, false) then end_test_drive("Test drive over: you got out")
    else
      N.BEGIN_TEXT_COMMAND_PRINT("STRING")
      N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(string.format("Test drive: %d s", math.ceil(left)))
      N.END_TEXT_COMMAND_PRINT(100, true)
    end
  end
end

function on_stop()
  undo_tuning()
  showroom(false)
  for _, o in ipairs(out) do N.REMOVE_BLIP(native.ref(o.blip)) end
  if drive and Nb.DOES_ENTITY_EXIST(drive.vehicle) then
    N.SET_ENTITY_AS_MISSION_ENTITY(drive.vehicle, true, true)
    N.DELETE_VEHICLE(native.ref(drive.vehicle))
  end
  N.REMOVE_BLIP(native.ref(blip))
end

local was_open = false
function tick()
  local ok, err = pcall(update)
  if not ok then log("update failed: " .. tostring(err)) end
  -- (Opening the tuning page sets up a session for the car you're in.)
  if Menu.Active() == nil or not Menu.IsOpen() then was_open = false end
  Menu.Update(config.menu_key, main)
  if Menu.IsOpen() and not was_open then was_open = true start_tuning(true) end
end

log("Car Dealer loaded: " .. config.menu_key .. " opens the menu")
