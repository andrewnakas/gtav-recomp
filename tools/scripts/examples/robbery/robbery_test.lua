-- robbery_test.lua: checks Robberies: mugging, cracking an ATM (and its cooldown), a bank job (alarm,
-- hot money paid once the police are lost, cooldown) and a cash truck. Times are shortened, and the
-- money it makes is put back. Needs --gtav_scripts_test=true.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)

local R = require("robbery_shared")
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
local function load(name)
  local m = joaat(name)
  N.REQUEST_MODEL(m)
  wait_until(function() return Nb.HAS_MODEL_LOADED(m) end, 5000)
  return m
end
local function clear_wanted()
  N.SET_PLAYER_WANTED_LEVEL(N.PLAYER_ID(), 0, false)
  N.SET_PLAYER_WANTED_LEVEL_NOW(N.PLAYER_ID(), false)
end

wait(3000)
check("robberies is running", R.menus ~= nil)
if not R.menus then log("robbery test done: 1 failure(s)") return end
local used = {"TASK_HANDS_UP", "IS_PLAYER_FREE_AIMING", "GET_ENTITY_PLAYER_IS_FREE_AIMING_AT", "TASK_SMART_FLEE_PED",
  "GET_CLOSEST_OBJECT_OF_TYPE", "SET_PLAYER_WANTED_LEVEL", "SET_PLAYER_WANTED_LEVEL_NOW", "IS_PLAYER_BEING_ARRESTED",
  "TASK_COWER", "SET_VEHICLE_DOOR_OPEN", "CREATE_PED_INSIDE_VEHICLE", "TASK_VEHICLE_DRIVE_WANDER",
  "TASK_USE_MOBILE_PHONE_TIMED", "HAS_ENTITY_CLEAR_LOS_TO_ENTITY", "SET_PED_AS_GROUP_MEMBER", "SET_PED_NEVER_LEAVES_GROUP",
  "SET_PED_RELATIONSHIP_GROUP_HASH", "GET_NTH_CLOSEST_VEHICLE_NODE_WITH_HEADING", "IS_PED_SHOOTING",
  "DISABLE_CONTROL_ACTION", "SET_PED_MOVE_RATE_OVERRIDE", "REMOVE_PED_FROM_GROUP"}
local missing = {}
for _, n in ipairs(used) do if not native.exists(n) then missing[#missing + 1] = n end end
check("every command Robberies uses exists", #missing == 0, table.concat(missing, " "))
local absent = {}
local models = {"STOCKADE", "S_M_M_SECURITY_01"}
for _, list in ipairs({R.TELLERS, R.ATMS, R.CREW, R.GETAWAY_CARS}) do for _, m in ipairs(list) do models[#models + 1] = m end end
for _, m in ipairs(models) do
  if not Nb.IS_MODEL_IN_CDIMAGE(joaat(m)) then absent[#absent + 1] = m end
end
check("every model it uses is in the game", #absent == 0, table.concat(absent, " "))
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), true)
R.test_scare = true  -- (witnesses drop their phones at once, until the witness checks below)
local function press(k) key.inject(k, true) wait(0) wait(0) key.inject(k, false) wait(0) wait(0) end
local x0, y0, z0 = Nv.GET_ENTITY_COORDS(me(), true)
local start_cash = R.cash()

-- Mugging.
local m = load("A_M_Y_HIPSTER_01")
local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 3.0, 0.0)
local victim = N.CREATE_PED(4, m, x, y, z, 180.0, false, false)
local c = R.cash()
check("mug someone", R.mug(victim))
check("their wallet", R.cash() > c, R.cash() - c)
check("not twice", not R.mug(victim))
clear_wanted()

-- An ATM (one placed here for the test).
x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 1.0, 0.0)
local am = load(R.ATMS[1])
local atm = N.CREATE_OBJECT(am, x, y, z - 1.0, false, false, false)
wait(300)
check("an ATM is found", R.atm_here() ~= nil)
R.config.atm_seconds = 3
c = R.cash()
check("start cracking it", R.crack_atm() and R.job() ~= nil)
check("it pays", wait_until(function() return R.job() == nil end, 6000) and R.cash() > c, R.cash() - c)
check("then it is empty for a while", not R.crack_atm())
N.DELETE_OBJECT(native.ref(atm))
clear_wanted()
wait(1000)

-- A bank.
N.SET_ENTITY_COORDS(me(), 147.0, -1044.0, 29.4, false, false, false, false)
wait(3000)
check("in a bank", R.bank_here() == 1, R.bank_here())
R.config.bank_seconds = 5
R.test_covering = true
check("the job starts", R.start_bank(1) and R.job() and #R.job().tellers > 0, R.job() and #R.job().tellers)
check("the alarm brings the police", N.GET_PLAYER_WANTED_LEVEL(N.PLAYER_ID()) >= 3, N.GET_PLAYER_WANTED_LEVEL(N.PLAYER_ID()))
check("the bags fill", wait_until(function() return R.job() == nil end, 8000) and R.hot() > 0, R.hot())
c = R.cash()
local loot = R.hot()
clear_wanted()
check("paid once the police are lost", wait_until(function() return R.hot() == 0 end, 3000) and R.cash() == c + loot,
  R.cash() - c)
check("the bank can't be hit again at once", not R.start_bank(1))
R.test_covering = nil

-- Witnesses: one who isn't scared gets through to the police; one who is drops the phone.
N.SET_ENTITY_COORDS(me(), x0, y0, z0, false, false, false, false)  -- (out of the bank: in the open)
wait(2000)
R.test_scare = nil
local wm = load("A_F_Y_HIPSTER_02")
local function a_witness()
  local wx, wy, wz = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 8.0, 0.0)
  local ped = N.CREATE_PED(4, wm, wx, wy, wz, Nf.GET_ENTITY_HEADING(me()) + 180.0, false, false)
  wait(500)
  return ped
end
local w1 = a_witness()
check("a witness reaches for the phone", R.find_witness(nil) ~= nil)
local called = R.called or 0
check("and calls the police", wait_until(function() return (R.called or 0) > called end, 9000)
  and N.GET_PLAYER_WANTED_LEVEL(N.PLAYER_ID()) >= 2, N.GET_PLAYER_WANTED_LEVEL(N.PLAYER_ID()))
clear_wanted()
local w2 = a_witness()
check("another witness", R.find_witness(nil) ~= nil)
local scared = R.scared or 0
R.test_scare = true  -- (as if you aimed at them)
check("aim at them and they drop the phone", wait_until(function() return (R.scared or 0) > scared end, 2000)
  and R.witness() == nil and N.GET_PLAYER_WANTED_LEVEL(N.PLAYER_ID()) == 0)
for _, ped in ipairs({w1, w2}) do if Nb.DOES_ENTITY_EXIST(ped) then N.DELETE_PED(native.ref(ped)) end end

-- A planned heist: Hawick, quiet, two gunmen, a getaway car and the vault.
local jobs0, noto0 = R.record.jobs, R.record.notoriety
R.setup.bank, R.setup.approach, R.setup.crew, R.setup.getaway, R.setup.vault = 2, 2, 3, true, true
check("set up a heist", R.set_up() and R.plan() and #R.plan().crew == 2, R.plan() and #R.plan().crew)
local b = R.BANKS[2]
N.SET_ENTITY_COORDS(me(), b[2], b[3], b[4], false, false, false, false)
wait(1000)
for i, c in ipairs(R.plan().crew) do
  N.SET_ENTITY_INVINCIBLE(c.ped, true)
  N.SET_ENTITY_COORDS(c.ped, b[2] + i, b[3] + 1.0, b[4], false, false, false, false)
end
check("the getaway car is parked outside", wait_until(function() return R.plan().car ~= nil end, 6000)
  and Nb.DOES_ENTITY_EXIST(R.plan().car))
wait(1500)
check("in the bank", R.bank_here() == 2, R.bank_here())
R.config.bank_seconds, R.config.escalate_seconds = 8, 3
local wanted_max = 0
local function watch() wanted_max = math.max(wanted_max, N.GET_PLAYER_WANTED_LEVEL(N.PLAYER_ID())) end
check("the heist starts quietly", R.start_bank(2) and R.job().quiet and N.GET_PLAYER_WANTED_LEVEL(N.PLAYER_ID()) == 0)
check("the crew covers the room", wait_until(function() watch() return R.job() and R.job().stage == "vault" end, 12000),
  R.job() and R.job().stage)
check("someone hit the alarm along the way", wanted_max >= 3 or (R.job() and R.job().alarm), wanted_max)
if R.job() and R.job().stage == "vault" then
  local j = R.job()
  local loot = j.loot
  -- A wrong pin costs time.
  if R.dial_distance(j.dial, j.targets[1]) <= 1 then press("Right") press("Right") press("Right") end
  press("Enter")
  check("a wrong pin costs time", j.penalty_until > game.time() and j.pin == 1)
  wait_until(function() watch() return game.time() >= j.penalty_until end, 5000)
  for pin = 1, 3 do
    local d = (j.targets[pin] - j.dial) % 100
    if d <= 50 then for _ = 1, d do press("Right") end else for _ = 1, 100 - d do press("Left") end end
    watch()
    press("Enter")
  end
  check("the vault opens", wait_until(function() return R.job() == nil end, 2000) and R.hot() == loot * 3, R.hot())
  check("more police the longer you stay", wanted_max >= 4, wanted_max)
  -- Away in the getaway car: the crew take their cut, the clean getaway pays a bonus.
  local hot = R.hot()
  N.SET_PED_INTO_VEHICLE(me(), R.plan().car, -1)
  wait(500)
  c = R.cash()
  clear_wanted()
  check("the heist pays out", wait_until(function() return R.hot() == 0 end, 3000))
  local expect = hot - math.floor(hot * 0.15 * 2) + math.floor(hot * 0.15)
  check("less the crew's cut, plus the getaway bonus", R.last_payout == expect and R.cash() == c + expect,
    tostring(R.last_payout) .. " vs " .. expect)
  check("the plan is over", R.plan() == nil)
end
R.call_off()
check("your record", R.record.jobs > jobs0 and R.record.notoriety > noto0,
  string.format("jobs %d notoriety %d (%s)", R.record.jobs, R.record.notoriety, R.notoriety_name()))
clear_wanted()
N.CLEAR_PED_TASKS_IMMEDIATELY(me())

-- A cash truck.
N.SET_ENTITY_COORDS(me(), x0, y0, z0, false, false, false, false)
wait(2000)
local v = R.find_truck()
check("a cash truck drives nearby", v and Nb.DOES_ENTITY_EXIST(v) and #R.truck().guards == 2)
if v then
  wait(2000)
  for _, g in ipairs(R.truck().guards) do N.SET_ENTITY_HEALTH(g, 0) end
  N.SET_VEHICLE_FORWARD_SPEED(v, 0.0)
  N.FREEZE_ENTITY_POSITION(v, true)
  wait(500)
  x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(v, 0.0, -4.2, 0.0)
  N.SET_ENTITY_COORDS(me(), x, y, z, false, false, false, false)
  wait(500)
  R.config.truck_seconds = 3
  check("at its back doors", R.at_truck_back())
  check("break in", R.break_in())
  check("the cash", wait_until(function() return R.job() == nil end, 6000) and R.hot() > 0 and R.truck() == nil, R.hot())
  c, loot = R.cash(), R.hot()
  clear_wanted()
  check("kept after losing the police", wait_until(function() return R.hot() == 0 end, 3000) and R.cash() == c + loot)
  N.FREEZE_ENTITY_POSITION(v, false)
end

-- Put things back.
local s = ({[0x0D7114C9] = 0, [0x9B22DBAF] = 1, [0x9B810FA2] = 2})[N.GET_ENTITY_MODEL(me()) & 0xFFFFFFFF]
if s then N.STAT_SET_INT(joaat("SP" .. s .. "_TOTAL_CASH"), start_cash, true) end
clear_wanted()
N.SET_ENTITY_COORDS(me(), x0, y0, z0, false, false, false, false)
N.SET_PLAYER_INVINCIBLE(N.PLAYER_ID(), false)
log("robbery test done: " .. failures .. " failure(s)")
