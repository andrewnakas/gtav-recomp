-- dealer_test.lua: checks Car Dealer: every catalogue car is in the 360 data, the showroom, buying,
-- storing, delivering, selling and a test drive. The money it moves is put back.
-- Needs --gtav_scripts_test=true.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)

local D = require("dealer_shared")
local failures = 0
local function check(name, ok, detail)
  if not ok then failures = failures + 1 end
  log((ok and "PASS " or "FAIL ") .. name .. (detail ~= nil and (": " .. tostring(detail)) or ""))
end
local function wait_until(f, ms)
  local t0 = game.time()
  while game.time() - t0 < ms do if f() then return true end wait(50) end
  return f()
end
local function me() return N.PLAYER_PED_ID() end

wait(3000)
check("car dealer is running", D.menus ~= nil)
if not D.menus then log("dealer test done: 1 failure(s)") return end
local used = {"GET_VEHICLE_COLOURS", "GET_VEHICLE_EXTRA_COLOURS", "SET_VEHICLE_EXTRA_COLOURS", "GET_VEHICLE_NUMBER_PLATE_TEXT",
  "SET_VEHICLE_NUMBER_PLATE_TEXT", "GET_DISPLAY_NAME_FROM_VEHICLE_MODEL", "GET_VEHICLE_CLASS", "GET_VEHICLE_BODY_HEALTH",
  "GET_CLOSEST_VEHICLE_NODE_WITH_HEADING", "SET_VEHICLE_DOORS_LOCKED", "SET_VEHICLE_MOD_KIT", "GET_NUM_VEHICLE_MODS",
  "SET_VEHICLE_MOD", "GET_VEHICLE_MOD", "TOGGLE_VEHICLE_MOD", "IS_TOGGLE_MOD_ON", "SET_VEHICLE_WINDOW_TINT",
  "GET_VEHICLE_WINDOW_TINT", "SET_VEHICLE_NUMBER_PLATE_TEXT_INDEX", "GET_VEHICLE_NUMBER_PLATE_TEXT_INDEX",
  "GET_CLOCK_DAY_OF_MONTH", "GET_CLOCK_MONTH"}
local missing = {}
for _, n in ipairs(used) do if not native.exists(n) then missing[#missing + 1] = n end end
check("every command Car Dealer uses exists", #missing == 0, table.concat(missing, " "))
local absent, count = {}, 0
for _, c in ipairs(D.CATALOGUE) do
  for _, m in ipairs(c[2]) do
    count = count + 1
    if not Nb.IS_MODEL_IN_CDIMAGE(joaat(m[1])) then absent[#absent + 1] = m[1] end
  end
end
check("every catalogue car is in the game (" .. count .. ")", #absent == 0, table.concat(absent, " "))

N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), true)
local x0, y0, z0 = Nv.GET_ENTITY_COORDS(me(), true)
local start_cash = D.cash()
local before = D.saved or ""
D.load_garage("")
check("no buying away from the dealer", D.buy("BLISTA", 16000) == nil)

-- At the dealership.
N.SET_ENTITY_COORDS(me(), D.DEALER.x, D.DEALER.y, D.DEALER.z, false, false, false, false)
check("the showroom fills", wait_until(function() return #D.shown() >= 4 end, 15000), #D.shown())
D.add_cash(100000)
local c0 = D.cash()
local v = D.buy("BLISTA", 16000)
check("buy a Blista", v ~= nil and #D.garage == 1, #D.garage)
check("it cost $16000", D.cash() == c0 - 16000, c0 .. " -> " .. D.cash())
check("it is saved", (D.saved or ""):find(tostring(joaat("BLISTA"))) ~= nil, D.saved)

-- Store it, deliver it again.
if v then
  N.SET_PED_INTO_VEHICLE(me(), v, -1)
  wait(500)
  check("store it", D.store_current() and not Nb.DOES_ENTITY_EXIST(v))
end
local d = D.deliver(1)
check("deliver it", d ~= nil and Nb.DOES_ENTITY_EXIST(d) and (N.GET_ENTITY_MODEL(d) & 0xFFFFFFFF) == (joaat("BLISTA") & 0xFFFFFFFF))
if d then
  local plate = (Ns.GET_VEHICLE_NUMBER_PLATE_TEXT(d) or ""):gsub("%s+$", "")
  check("with its plate", D.garage[1] and plate == D.garage[1].plate, plate)
  -- Sell it.
  N.SET_PED_INTO_VEHICLE(me(), d, -1)
  wait(500)
  local c1 = D.cash()
  local got = D.sell_current()
  check("sell it", got and got > 1000 and D.cash() == c1 + got, got)
  check("and it leaves the garage", #D.garage == 0, #D.garage)
end

-- Tuning: a new Buffalo, red, engine level 2 (if it has two), a turbo.
N.SET_ENTITY_COORDS(me(), D.DEALER.x, D.DEALER.y, D.DEALER.z, false, false, false, false)
wait(1000)
D.add_cash(200000)
local tv = D.buy("BUFFALO", 35000)
check("buy a Buffalo to tune", tv ~= nil)
if tv then
  N.SET_PED_INTO_VEHICLE(me(), tv, -1)
  wait(500)
  check("start tuning", D.start_tuning(true) and D.tuning() ~= nil)
  local engine = math.min(2, N.GET_NUM_VEHICLE_MODS(tv, 11))
  local red = 5  -- (PAINT[5] is red)
  D.set_part("p", red)
  if engine > 0 then D.set_part(11, engine) end
  D.set_part(18, 1)
  local expect = 1000 + engine * 8000 + 15000
  check("the bill", D.bill() == expect, D.bill() .. " vs " .. expect)
  local c2 = D.cash()
  check("pay for it", D.pay_tuning() and D.cash() == c2 - expect, c2 - D.cash())
  local i = D.find_owned(tv)
  local saved = i and D.garage[i]
  check("the garage keeps the upgrades", saved and saved.p == D.PAINT[red][2] and (saved.mods[11] or 0) == engine
    and saved.mods[18] == 1, saved and (saved.p .. " " .. tostring(saved.mods[11]) .. " " .. tostring(saved.mods[18])))
  -- Try on a colour, then put it back.
  D.start_tuning(true)
  D.set_part("p", 1)
  check("trying on costs nothing yet", D.bill() == 1000, D.bill())
  local cu = D.cash()
  D.undo_tuning()
  local p1, s1 = native.ref(), native.ref()
  N.GET_VEHICLE_COLOURS(tv, p1, s1)
  check("put back as it was, for free", p1:int() == D.PAINT[red][2] and D.cash() == cu, p1:int())
  -- Stored and delivered: the upgrades come back.
  check("store the tuned car", D.store_current())
  local d2 = D.deliver(i)
  check("delivered with its upgrades", d2 and N.GET_VEHICLE_MOD(d2, 11) + 1 == engine and Nb.IS_TOGGLE_MOD_ON(d2, 18),
    d2 and (N.GET_VEHICLE_MOD(d2, 11) + 1))
  check("and a blip", #D.out >= 1, #D.out)
  -- Insured, then wrecked: a claim brings it back.
  local c3 = D.cash()
  check("insure it", D.insure(i) and D.cash() == c3 - math.floor(35000 * 0.08), c3 - D.cash())
  if d2 then N.EXPLODE_VEHICLE(d2, true, false) end
  check("wrecked: waiting for a claim", wait_until(function() return D.garage[i] and D.garage[i].wrecked end, 5000))
  local c4 = D.cash()
  local d3 = D.deliver(i)
  check("the claim brings it back", d3 ~= nil and D.cash() == c4 - 1000 and not D.garage[i].wrecked, c4 - D.cash())
  -- An uninsured wreck is gone.
  N.SET_ENTITY_COORDS(me(), D.DEALER.x, D.DEALER.y, D.DEALER.z, false, false, false, false)
  wait(500)
  local u = D.buy("ASEA", 12000)
  local n = #D.garage
  if u then N.EXPLODE_VEHICLE(u, true, false) end
  check("an uninsured wreck is written off", wait_until(function() return #D.garage == n - 1 end, 5000), #D.garage)
  if d3 then N.SET_ENTITY_AS_MISSION_ENTITY(d3, true, true) N.DELETE_VEHICLE(native.ref(d3)) end
end

-- Finance: a fifth down, payments, and repossession after two missed.
N.SET_ENTITY_COORDS(me(), D.DEALER.x, D.DEALER.y, D.DEALER.z, false, false, false, false)
wait(500)
local c5 = D.cash()
-- (not today's deal, which would be cheaper)
local fname, fprice = "GRANGER", 35000
if D.deal() == fname then fname, fprice = "LANDSTALKER", 58000 end
local down, owed = math.floor(fprice * 0.2), math.floor((fprice - math.floor(fprice * 0.2)) * 1.1)
local f = D.buy(fname, fprice, true)
local fi = f and D.find_owned(f)
check("buy on finance: a fifth down", f ~= nil and D.cash() == c5 - down, c5 - D.cash())
check("the rest owed, with interest", fi and D.garage[fi].owed == owed, fi and D.garage[fi].owed)
D.payments()
local due = math.floor(fprice * 0.1)
check("a payment", fi and D.garage[fi].owed == owed - due and D.cash() == c5 - down - due, fi and D.garage[fi].owed)
local keep = D.cash()
D.add_cash(-keep)
local n = #D.garage
D.payments()
check("a missed payment", #D.garage == n and fi and D.garage[fi].missed == 1)
D.payments()
check("two missed: repossessed", #D.garage == n - 1, #D.garage)
D.add_cash(keep)

-- Today's deal: a quarter off.
local dn, dp = D.deal()
local c6 = D.cash()
check("today's deal costs less", D.buy(dn, dp * 2) ~= nil and D.cash() == c6 - dp, string.format("%s %d", dn, c6 - D.cash()))

-- A test drive (shortened).
N.SET_ENTITY_COORDS(me(), D.DEALER.x, D.DEALER.y, D.DEALER.z, false, false, false, false)
wait(1000)
D.config.test_drive_seconds = 4
local t = D.test_drive("BUFFALO")
check("a test drive puts you in the car", t ~= nil and Nb.IS_PED_IN_VEHICLE(me(), t, false))
check("it ends by itself", wait_until(function() return D.drive() == nil end, 9000))
check("and brings you back", D.near_dealer(15.0) and not Nb.IS_PED_IN_ANY_VEHICLE(me(), false))
wait_until(function() return Nb.IS_SCREEN_FADED_IN() end, 3000)

-- Put things back.
D.add_cash(start_cash - D.cash())
D.load_garage(before)
N.SET_ENTITY_COORDS(me(), x0, y0, z0, false, false, false, false)
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), false)
log("dealer test done: " .. failures .. " failure(s)")
