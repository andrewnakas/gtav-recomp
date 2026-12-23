-- Robberies: an original example mod in the spirit of the popular PC robbery scripts. (The
-- game's own convenience store holdups stay as they are.)
--
--   Banks       walk into a bank branch (the blips) with a gun out: aim at a teller and keep the
--               room covered while the bags fill (bar at the bottom). The money is yours when you
--               lose the police; die or get caught and it's gone. The longer you stay after the
--               alarm, the more police come.
--   Heists      M menu -> Plan a bank job: pick the bank, the approach (Loud: the alarm goes at
--               once; Quiet: nobody calls it in until something goes wrong), a crew (gunmen who
--               cover the room and fight with you, for a cut), a getaway car (a bonus if you get
--               away in it) and the vault (a dial to crack after the drawers: three times the money).
--   Vault dial  Left / Right (or the D-pad) turn the dial; the tumbler bar fills as you get close;
--               Enter (or A) sets the pin. Three pins open the vault; a wrong pin costs time.
--   ATMs        stand at an ATM, M menu -> Crack this ATM: 10 s of work, cash.
--   Mugging     aim at someone close: they put their hands up and hand over their wallet.
--   Witnesses   someone who sees an ATM job or a mugging reaches for their phone: aim at them
--               before they get through, or the police are on the way.
--   Cash trucks M menu -> Find a cash truck: one drives nearby (blip). Stop it, deal with the
--               guards, and break into the back. Police come; lose them to keep it.
--   Record      jobs, money taken, best haul and notoriety (it makes the alarm bring more police;
--               it fades as you lie low).
-- Each bank and ATM can be hit again after a while. M opens the menu (change it in `config`;
-- also in the controller's Mods menu).

local Menu = require("menu")
local ui = require("ui")
local R = require("robbery_shared")

local config = {
  menu_key = "M", bank_seconds = 30, atm_seconds = 10, truck_seconds = 8, mug_range = 7.0,
  bank_cooldown_minutes = 20, atm_cooldown_minutes = 10, crew_cut = 0.15, getaway_bonus = 0.15,
  witness_seconds = 6, escalate_seconds = 20, vault_penalty_seconds = 3,
}
local BANKS = {
  {"Fleeca, Legion Square", 147.0, -1044.0, 29.4}, {"Fleeca, Hawick", 311.0, -282.0, 54.2},
  {"Fleeca, Burton", -351.0, -49.0, 49.0}, {"Fleeca, Rockford Hills", -1212.0, -330.0, 37.8},
  {"Fleeca, Banham Canyon", -2962.6, 482.6, 15.7}, {"Fleeca, Route 68", 1175.0, 2706.0, 38.1},
  {"Blaine County Savings, Paleto", -104.0, 6477.0, 31.6},
}
local ATMS = {"prop_atm_01", "prop_atm_02", "prop_atm_03", "prop_fleeca_atm"}
local TELLERS = {"A_F_Y_BUSINESS_01", "A_M_Y_BUSINESS_01", "A_F_M_BUSINESS_02"}
local CREW = {"G_M_Y_LOST_01", "G_M_Y_LOST_02", "S_M_Y_DEALER_01"}
local GETAWAY_CARS = {"SULTAN", "FUGITIVE", "BUFFALO"}
R.config, R.BANKS, R.ATMS, R.TELLERS, R.CREW, R.GETAWAY_CARS = config, BANKS, ATMS, TELLERS, CREW, GETAWAY_CARS

local function me() return N.PLAYER_PED_ID() end
local function player() return N.PLAYER_ID() end
local function notify(text)
  N.BEGIN_TEXT_COMMAND_THEFEED_POST("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME(text)
  N.END_TEXT_COMMAND_THEFEED_POST_TICKER(false, false)
end
local function sound(name, set) N.PLAY_SOUND_FRONTEND(-1, name, set or "HUD_FRONTEND_DEFAULT_SOUNDSET", true) end
local CHARACTERS = {[0x0D7114C9] = 0, [0x9B22DBAF] = 1, [0x9B810FA2] = 2}
local function cash_stat()
  local c = CHARACTERS[N.GET_ENTITY_MODEL(me()) & 0xFFFFFFFF]
  return c and joaat("SP" .. c .. "_TOTAL_CASH")
end
local function cash()
  local s = cash_stat()
  if not s then return 0 end
  local r = native.ref()
  N.STAT_GET_INT(s, r, -1)
  return r:int()
end
local function pay(n, why)
  local s = cash_stat()
  if s then N.STAT_SET_INT(s, cash() + n, true) end
  sound("PICK_UP")
  notify(string.format("%s: ~g~$%d~s~", why, n))
end
R.cash = cash
local function wanted(level)
  level = math.min(level, 5)
  if N.GET_PLAYER_WANTED_LEVEL(player()) < level then
    N.SET_PLAYER_WANTED_LEVEL(player(), level, false)
    N.SET_PLAYER_WANTED_LEVEL_NOW(player(), false)
  end
end
local function load_model(m)
  if not Nb.IS_MODEL_IN_CDIMAGE(m) then return false end
  N.REQUEST_MODEL(m)
  local t0 = game.time()
  while not Nb.HAS_MODEL_LOADED(m) do
    if game.time() - t0 > 5000 then return false end
    wait(0)
  end
  return true
end
local function dist2(x1, y1, x2, y2) return (x1 - x2) ^ 2 + (y1 - y2) ^ 2 end
local function alive(e) return e and e ~= 0 and Nb.DOES_ENTITY_EXIST(e) and not Nb.IS_ENTITY_DEAD(e) end

-- Cooldowns, in game time ms (real time), kept for the session.
local cooldown = {}
local function cooling(id) return cooldown[id] and game.time() < cooldown[id] end

--- your record ------------------------------------------------------------------------------------

local record = {jobs = 0, stolen = 0, best = 0, notoriety = 0}
local RECORD = {"jobs", "stolen", "best", "notoriety"}
do
  local i = 0
  for v in storage.get("record", ""):gmatch("[^,]+") do i = i + 1 if RECORD[i] then record[RECORD[i]] = tonumber(v) or 0 end end
end
local function save_record()
  local parts = {}
  for i, k in ipairs(RECORD) do parts[i] = tostring(math.floor(record[k])) end
  storage.set("record", table.concat(parts, ","))
end
local function heat(n) record.notoriety = math.min(100, record.notoriety + n) save_record() end
local function notoriety_name()
  local n = record.notoriety
  if n >= 60 then return "Public enemy" elseif n >= 30 then return "Wanted" elseif n >= 10 then return "Known" end
  return "Unknown"
end
R.record, R.notoriety_name = record, notoriety_name
-- How many stars the alarm brings: 3, 4 when you're Wanted.
local function alarm_stars() return record.notoriety >= 30 and 4 or 3 end
R.alarm_stars = alarm_stars

--- the plan: crew and getaway car -----------------------------------------------------------------

local plan = nil  -- {bank, approach (1 loud, 2 quiet), crew = {peds}, car, car_blip, vault, blip}
R.plan = function() return plan end
local setup = {bank = 1, approach = 1, crew = 1, getaway = true, vault = true}
R.setup = setup

local function dismiss_crew()
  if not plan then return end
  for _, c in ipairs(plan.crew) do
    if Nb.DOES_ENTITY_EXIST(c.ped) then
      if c.blip then N.REMOVE_BLIP(native.ref(c.blip)) end
      N.REMOVE_PED_FROM_GROUP(c.ped)
      if alive(c.ped) then N.TASK_WANDER_STANDARD(c.ped, 10.0, 10) end
      N.SET_PED_AS_NO_LONGER_NEEDED(native.ref(c.ped))
    end
  end
  plan.crew = {}
end
local function call_off()
  if not plan then return end
  dismiss_crew()
  if plan.car_blip then N.REMOVE_BLIP(native.ref(plan.car_blip)) end
  if plan.blip then N.REMOVE_BLIP(native.ref(plan.blip)) end
  if Nb.DOES_ENTITY_EXIST(plan.car) then N.SET_VEHICLE_AS_NO_LONGER_NEEDED(native.ref(plan.car)) end
  plan = nil
end
R.call_off = call_off

local function set_up()
  call_off()
  local b = BANKS[setup.bank]
  plan = {bank = setup.bank, approach = setup.approach, crew = {}, vault = setup.vault}
  -- The crew: armed, armoured, in your group (they follow you and fight whoever fights you).
  local px, py, pz = Nv.GET_ENTITY_COORDS(me(), true)
  local group = N.GET_PED_GROUP_INDEX(me())
  for i = 1, setup.crew - 1 do
    local m = joaat(CREW[(i - 1) % #CREW + 1])
    if load_model(m) then
      local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), i * 1.5 - 2.25, -2.0, 0.0)
      local ped = N.CREATE_PED(4, m, x, y, z, Nf.GET_ENTITY_HEADING(me()), false, false)
      N.SET_MODEL_AS_NO_LONGER_NEEDED(m)
      if ped ~= 0 then
        N.SET_PED_AS_GROUP_MEMBER(ped, group)
        N.SET_PED_NEVER_LEAVES_GROUP(ped, true)
        N.SET_PED_RELATIONSHIP_GROUP_HASH(ped, N.GET_PED_RELATIONSHIP_GROUP_HASH(me()))
        N.GIVE_WEAPON_TO_PED(ped, joaat("WEAPON_SMG"), 600, false, true)
        N.SET_PED_ARMOUR(ped, 100)
        N.SET_PED_ACCURACY(ped, 45)
        N.SET_PED_COMBAT_ABILITY(ped, 2)
        N.SET_PED_CAN_SWITCH_WEAPON(ped, true)
        local bl = N.ADD_BLIP_FOR_ENTITY(ped)
        N.SET_BLIP_COLOUR(bl, 3)
        N.SET_BLIP_SCALE(bl, 0.6)
        plan.crew[#plan.crew + 1] = {ped = ped, blip = bl}
      end
    end
  end
  -- The getaway car is parked when you get near the bank (the roads there are loaded by then).
  plan.car_pending = setup.getaway
  plan.blip = N.ADD_BLIP_FOR_COORD(b[2], b[3], b[4])
  N.SET_BLIP_COLOUR(plan.blip, 5)
  N.SET_BLIP_ROUTE(plan.blip, true)
  notify(string.format("~y~%s~s~: %s approach%s%s. Aim at a teller to start.", b[1],
    plan.approach == 2 and "quiet" or "loud", #plan.crew > 0 and string.format(", crew of %d", #plan.crew) or "",
    plan.car_pending and ", getaway car outside" or ""))
  return true
end
R.set_up = set_up

-- The getaway car: on the road near the bank, unlocked, engine running.
local function park_getaway()
  local b = BANKS[plan.bank]
  plan.car_pending = false
  local m = joaat(GETAWAY_CARS[math.random(#GETAWAY_CARS)])
  if not load_model(m) then return end
  local x, y, z, h = nil, nil, nil, 0.0
  local pos, hd = native.ref(), native.ref()
  for n = 1, 6 do  -- (the 1st to 6th closest road points: one outside the doors, not in the lobby)
    if Nb.GET_NTH_CLOSEST_VEHICLE_NODE_WITH_HEADING(b[2], b[3], b[4], n, pos, hd, native.ref(), 1, 3.0, 0) then
      local nx, ny, nz = pos:vec()
      local d = dist2(nx, ny, b[2], b[3])
      if d < 80 * 80 and d > 8 * 8 then x, y, z, h = nx, ny, nz, hd:float() break end
    end
  end
  if not x then N.SET_MODEL_AS_NO_LONGER_NEEDED(m) return end
  local v = N.CREATE_VEHICLE(m, x, y, z + 0.5, h, false, false)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(m)
  if v == 0 then return end
  N.SET_ENTITY_AS_MISSION_ENTITY(v, true, true)
  N.SET_VEHICLE_ON_GROUND_PROPERLY(v)
  N.SET_VEHICLE_DOORS_LOCKED(v, 1)
  N.SET_VEHICLE_ENGINE_ON(v, true, true, false)
  N.SET_VEHICLE_COLOURS(v, 0, 0)
  plan.car = v
  plan.car_blip = N.ADD_BLIP_FOR_ENTITY(v)
  N.SET_BLIP_SPRITE(plan.car_blip, 225)
  N.SET_BLIP_COLOUR(plan.car_blip, 3)
  notify("Your getaway car is parked outside (blue)")
end
R.park_getaway = function() if plan then park_getaway() end return plan and plan.car end

local function is_crew(ped)
  if not plan then return false end
  for _, c in ipairs(plan.crew) do if c.ped == ped then return true end end
  return false
end

-- Crew still standing near the bank keep the room covered.
local function crew_covering(x, y)
  if not plan then return false end
  for _, c in ipairs(plan.crew) do
    if alive(c.ped) then
      local cx, cy = Nv.GET_ENTITY_COORDS(c.ped, true)
      if dist2(cx, cy, x, y) < 22 * 22 then return true end
    end
  end
  return false
end
local function crew_alive()
  local n = 0
  if plan then for _, c in ipairs(plan.crew) do if alive(c.ped) then n = n + 1 end end end
  return n
end
R.crew_alive = crew_alive

--- hot money: paid when the police are lost -------------------------------------------------------

local hot = 0
local hot_from_plan = false
R.hot = function() return hot end
local function take_hot(n, why, planned)
  hot = hot + n
  hot_from_plan = hot_from_plan or planned
  notify(string.format("%s: $%d. ~y~Lose the police to keep it.~s~", why, n))
end
local function payout()
  local total, parts = hot, {}
  if hot_from_plan and plan then
    local c = crew_alive()
    if c > 0 then
      local cut = math.floor(hot * config.crew_cut * c)
      total = total - cut
      parts[#parts + 1] = string.format("crew cut -$%d", cut)
    end
    if plan.car and alive(plan.car) and Nb.IS_PED_IN_VEHICLE(me(), plan.car, false) then
      local bonus = math.floor(hot * config.getaway_bonus)
      total = total + bonus
      parts[#parts + 1] = string.format("clean getaway +$%d", bonus)
    end
  end
  pay(total, "You got away with it" .. (#parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or ""))
  record.jobs = record.jobs + 1
  record.stolen = record.stolen + total
  record.best = math.max(record.best, total)
  save_record()
  R.last_payout = total
  hot, hot_from_plan = 0, false
  if R.last_was_plan then call_off() R.last_was_plan = nil end
end

--- witnesses --------------------------------------------------------------------------------------

local witness = nil  -- {ped, calls_at}
R.witness = function() return witness end
local function clear_witness()
  if witness and witness.blip then N.REMOVE_BLIP(native.ref(witness.blip)) end
  witness = nil
end
-- The nearest person who can see you (not `except`) takes out their phone.
local function find_witness(except)
  if witness then return witness end
  local p = me()
  local px, py = Nv.GET_ENTITY_COORDS(p, true)
  local best, bd = nil, 30 * 30
  for _, ped in ipairs(world.peds()) do
    if ped ~= p and ped ~= except and Nb.IS_PED_HUMAN(ped) and not Nb.IS_ENTITY_DEAD(ped)
      and not Nb.IS_PED_IN_ANY_VEHICLE(ped, false) and not Nb.IS_PED_A_PLAYER(ped) then
      local x, y = Nv.GET_ENTITY_COORDS(ped, true)
      local d = dist2(x, y, px, py)
      if d < bd and d > 2 * 2 and Nb.HAS_ENTITY_CLEAR_LOS_TO_ENTITY(ped, p, 17) then
        if not is_crew(ped) then best, bd = ped, d end
      end
    end
  end
  if not best then return nil end
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(best, true)
  N.CLEAR_PED_TASKS(best)
  N.TASK_USE_MOBILE_PHONE_TIMED(best, config.witness_seconds * 1000 + 1000)
  witness = {ped = best, calls_at = game.time() + config.witness_seconds * 1000}
  witness.blip = N.ADD_BLIP_FOR_ENTITY(best)
  N.SET_BLIP_COLOUR(witness.blip, 1)
  N.SET_BLIP_SCALE(witness.blip, 0.6)
  notify("~r~A witness~s~ is calling the police: aim at them")
  return witness
end
R.find_witness = find_witness

local function witness_update(aimed)
  local w = witness
  if not alive(w.ped) then clear_witness() return end
  local p = me()
  local x, y, z = Nv.GET_ENTITY_COORDS(w.ped, true)
  local px, py = Nv.GET_ENTITY_COORDS(p, true)
  if aimed == w.ped or R.test_scare then
    N.CLEAR_PED_TASKS(w.ped)
    N.TASK_HANDS_UP(w.ped, 4000, p, -1, false)
    N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(w.ped, false)
    notify("The witness drops the phone")
    R.scared = (R.scared or 0) + 1
    clear_witness()
    return
  end
  if dist2(x, y, px, py) > 120 * 120 then clear_witness() return end
  local left = (w.calls_at - game.time()) / 1000.0
  if left <= 0 then
    N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(w.ped, false)
    N.TASK_SMART_FLEE_PED(w.ped, p, 200.0, -1, false, false)
    wanted(2)
    notify("~r~The witness got through to the police~s~")
    R.called = (R.called or 0) + 1
    clear_witness()
    return
  end
  ui.text3d(string.format("calling the police  %.0f", math.ceil(left)), x, y, z + 1.1, {scale = 0.35})
end

--- mugging ----------------------------------------------------------------------------------------

local mugged = {}  -- ped -> true
local function mug(ped)
  if mugged[ped] or Nb.IS_PED_A_PLAYER(ped) or Nb.IS_ENTITY_DEAD(ped) or not Nb.IS_PED_HUMAN(ped) then return false end
  if Nb.IS_PED_IN_ANY_VEHICLE(ped, false) then return false end
  mugged[ped] = true
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(ped, true)
  N.CLEAR_PED_TASKS(ped)
  N.TASK_HANDS_UP(ped, 3000, me(), -1, false)
  find_witness(ped)
  local t0 = game.time()
  while game.time() - t0 < 2500 do wait(0) end
  if Nb.IS_ENTITY_DEAD(ped) then return false end
  pay(math.random(20, 220), "Wallet")
  N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(ped, false)
  N.TASK_SMART_FLEE_PED(ped, me(), 200.0, -1, false, false)
  heat(1)
  return true
end
R.mug = mug

--- ATMs -------------------------------------------------------------------------------------------

local function atm_here()
  local x, y, z = Nv.GET_ENTITY_COORDS(me(), true)
  for _, m in ipairs(ATMS) do
    local o = N.GET_CLOSEST_OBJECT_OF_TYPE(x, y, z, 2.0, joaat(m), false, false, false)
    if o ~= 0 then return o end
  end
  return nil
end
R.atm_here = atm_here

local job = nil  -- the job in progress: {kind, ends, ...}
R.job = function() return job end

local function crack_atm()
  local atm = atm_here()
  if not atm then notify("Stand at an ATM") return false end
  local ax, ay = Nv.GET_ENTITY_COORDS(atm, true)
  local id = string.format("atm%.0f,%.0f", ax, ay)
  if cooling(id) then notify("This ATM is empty for now") return false end
  job = {kind = "atm", id = id, started = game.time(), ends = game.time() + config.atm_seconds * 1000, x = ax, y = ay}
  N.TASK_START_SCENARIO_IN_PLACE(me(), "WORLD_HUMAN_HAMMERING", 0, true)
  find_witness(nil)
  return true
end
R.crack_atm = crack_atm

--- banks ------------------------------------------------------------------------------------------

local function bank_here()
  local x, y, z = Nv.GET_ENTITY_COORDS(me(), true)
  for i, b in ipairs(BANKS) do
    if dist2(x, y, b[2], b[3]) < 15 * 15 and math.abs(z - b[4]) < 6 then return i end
  end
  return nil
end
R.bank_here = bank_here

local function raise_alarm(why)
  if not job or job.alarm then return end
  job.alarm, job.alarm_t = true, game.time()
  wanted(alarm_stars())
  notify("~r~" .. (why or "The alarm is ringing.") .. "~s~ Keep the room covered while the bags fill.")
end
R.raise_alarm = raise_alarm

local function start_bank(i)
  local b = BANKS[i]
  if cooling("bank" .. i) then notify(b[1] .. " has nothing left in the drawers yet") return false end
  if job then return false end
  -- Tellers: whoever works there, and staff of ours if nobody does.
  local tellers = {}
  local crew = {}
  if plan then for _, c in ipairs(plan.crew) do crew[c.ped] = true end end
  for _, ped in ipairs(world.peds()) do
    if ped ~= me() and not crew[ped] and Nb.IS_PED_HUMAN(ped) and not Nb.IS_ENTITY_DEAD(ped) then
      local px, py = Nv.GET_ENTITY_COORDS(ped, true)
      if dist2(px, py, b[2], b[3]) < 14 * 14 then tellers[#tellers + 1] = ped end
    end
  end
  local ours = {}
  if #tellers == 0 then
    for k = 1, 2 do
      local m = joaat(TELLERS[k])
      if load_model(m) then
        local ped = N.CREATE_PED(4, m, b[2] + k * 1.5 - 2.0, b[3] + 1.0, b[4], 0.0, false, false)
        N.SET_MODEL_AS_NO_LONGER_NEEDED(m)
        if ped ~= 0 then tellers[#tellers + 1], ours[#ours + 1] = ped, ped end
      end
    end
  end
  for _, ped in ipairs(tellers) do
    N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(ped, true)
    N.CLEAR_PED_TASKS(ped)
    N.TASK_HANDS_UP(ped, config.bank_seconds * 1000 + 5000, me(), -1, false)
  end
  local planned = plan ~= nil and plan.bank == i
  local t = game.time()
  job = {kind = "bank", id = "bank" .. i, bank = i, started = t, ends = t + config.bank_seconds * 1000,
    x = b[2], y = b[3], tellers = tellers, ours = ours, loot = math.random(25, 60) * 1000, stage = "drawers",
    planned = planned, quiet = planned and plan.approach == 2, vault = planned and plan.vault}
  heat(5)
  if job.quiet then
    -- Quiet: someone gets to the alarm some time between half and nine tenths of the way, or at
    -- once if you fire a shot or lose control of the room.
    job.alarm_at = t + math.floor(config.bank_seconds * 1000 * (0.5 + 0.4 * math.random()))
    notify("~y~Quiet:~s~ nobody has hit the alarm yet. Keep the room covered and don't shoot.")
  else
    raise_alarm()
  end
  return true
end
R.start_bank = start_bank

-- The vault: three pins on a 0-99 dial.
local function dial_distance(a, b) local d = math.abs(a - b) % 100 return math.min(d, 100 - d) end
local function start_vault()
  job.stage = "vault"
  job.dial = math.random(0, 99)
  job.targets = {math.random(0, 99), math.random(0, 99), math.random(0, 99)}
  job.pin = 1
  job.step_at, job.penalty_until = 0, 0
  job.vault_loot = job.loot * 2
  for _, ped in ipairs(job.tellers) do
    if Nb.DOES_ENTITY_EXIST(ped) then N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(ped, false) N.TASK_COWER(ped, -1) end
  end
  notify("The drawers are empty. ~y~Now the vault:~s~ Left / Right turn the dial, Enter sets a pin.")
end
R.dial_distance = dial_distance

local function vault_update(t)
  -- (No walking off or shooting while your hands are on the dial.)
  for _, c in ipairs({21, 22, 24, 25, 30, 31, 23, 37, 44, 140, 141, 142}) do N.DISABLE_CONTROL_ACTION(0, c, true) end
  if t >= job.penalty_until then
    local left = key.down("Left") or pad.down("Left")
    local right = key.down("Right") or pad.down("Right")
    local pressed = key.pressed("Left") or key.pressed("Right") or pad.pressed("Left") or pad.pressed("Right")
    if (left or right) and (pressed or t >= job.step_at) then
      job.dial = (job.dial + (right and 1 or -1)) % 100
      job.step_at = t + (pressed and 350 or 60)  -- (a press is one step; holding turns it)
      sound("NAV_LEFT_RIGHT")
    end
    if key.pressed("Enter") or pad.pressed("A") then
      if dial_distance(job.dial, job.targets[job.pin]) <= 1 then
        sound("SELECT")
        job.pin = job.pin + 1
        if job.pin > #job.targets then
          job.vault_open = true
          return true
        end
      else
        sound("ERROR")
        job.penalty_until = t + config.vault_penalty_seconds * 1000
      end
    end
  end
  local close = 1.0 - dial_distance(job.dial, job.targets[job.pin]) / 50.0
  ui.box(0.40, 0.70, 0.20, 0.215, {0, 0, 0, 160})
  ui.text(string.format("VAULT  PIN %d/3", job.pin), 0.5, 0.705, {centre = true, scale = 0.4, outline = true})
  ui.text(string.format("%02d", job.dial), 0.5, 0.735, {centre = true, scale = 1.0, outline = true,
    colour = t < job.penalty_until and {240, 70, 70, 255} or {255, 255, 255, 255}})
  ui.bar("TUMBLER", close ^ 3, 0.41, 0.86, {width = 0.18, colour = close > 0.97 and {80, 230, 80, 230} or {255, 200, 40, 220}})
  ui.text("Left / Right turn    Enter sets the pin", 0.5, 0.885, {centre = true, scale = 0.28})
  return false
end

--- cash trucks ------------------------------------------------------------------------------------

local truck = nil  -- {vehicle, guards, blip}
R.truck = function() return truck end
local function release_truck()
  if not truck then return end
  if truck.blip then N.REMOVE_BLIP(native.ref(truck.blip)) end
  for _, g in ipairs(truck.guards) do if Nb.DOES_ENTITY_EXIST(g) then N.SET_PED_AS_NO_LONGER_NEEDED(native.ref(g)) end end
  if Nb.DOES_ENTITY_EXIST(truck.vehicle) then N.SET_VEHICLE_AS_NO_LONGER_NEEDED(native.ref(truck.vehicle)) end
  truck = nil
end
local function find_truck()
  release_truck()
  local model, guard = joaat("STOCKADE"), joaat("S_M_M_SECURITY_01")
  if not load_model(model) or not load_model(guard) then notify("No cash trucks today") return nil end
  local px, py, pz = Nv.GET_ENTITY_COORDS(me(), true)
  local a = math.random() * 2 * math.pi
  local pos, h = native.ref(), native.ref()
  local x, y, z = px + math.cos(a) * 250, py + math.sin(a) * 250, pz
  if Nb.GET_CLOSEST_VEHICLE_NODE_WITH_HEADING(x, y, z, pos, h, 1, 3.0, 0) then x, y, z = pos:vec() end
  local v = N.CREATE_VEHICLE(model, x, y, z, h:float(), false, false)
  local guards = {}
  for seat = -1, 0 do
    local g = N.CREATE_PED_INSIDE_VEHICLE(v, 4, guard, seat, false, false)
    N.GIVE_WEAPON_TO_PED(g, joaat("WEAPON_PISTOL"), 120, false, true)
    N.SET_PED_COMBAT_ATTRIBUTES(g, 46, true)
    guards[#guards + 1] = g
  end
  N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
  N.SET_MODEL_AS_NO_LONGER_NEEDED(guard)
  N.TASK_VEHICLE_DRIVE_WANDER(guards[1], v, 14.0, 786603)
  local blip = N.ADD_BLIP_FOR_ENTITY(v)
  N.SET_BLIP_SPRITE(blip, 67)
  N.SET_BLIP_COLOUR(blip, 2)
  truck = {vehicle = v, guards = guards, blip = blip, loot = math.random(8, 20) * 1000}
  notify("A cash truck is on the move nearby (green). Stop it.")
  return v
end
R.find_truck = find_truck

local function at_truck_back()
  if not truck or not Nb.DOES_ENTITY_EXIST(truck.vehicle) then return false end
  local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(truck.vehicle, 0.0, -4.2, 0.0)
  local px, py = Nv.GET_ENTITY_COORDS(me(), true)
  return dist2(x, y, px, py) < 2.5 * 2.5 and Nf.GET_ENTITY_SPEED(truck.vehicle) < 1.0
end
R.at_truck_back = at_truck_back
local function break_in()
  if not at_truck_back() then notify("Stop the truck and stand at its back doors") return false end
  for _, g in ipairs(truck.guards) do
    if Nb.DOES_ENTITY_EXIST(g) and not Nb.IS_ENTITY_DEAD(g) and Nb.IS_PED_IN_VEHICLE(g, truck.vehicle, false) then
      N.TASK_LEAVE_VEHICLE(g, truck.vehicle, 0)
      N.TASK_COMBAT_PED(g, me(), 0, 16)
    end
  end
  job = {kind = "truck", started = game.time(), ends = game.time() + config.truck_seconds * 1000}
  wanted(2)
  heat(2)
  return true
end
R.break_in = break_in

--- the job in progress ----------------------------------------------------------------------------

local function end_job(ok)
  local j = job
  job = nil
  if not j then return end
  if j.kind == "atm" then
    N.CLEAR_PED_TASKS(me())
    if ok then
      cooldown[j.id] = game.time() + config.atm_cooldown_minutes * 60000
      pay(math.random(200, 900), "ATM")
      heat(1)
      if math.random() < 0.2 then wanted(1) notify("The ATM camera caught you") end
    end
  elseif j.kind == "bank" then
    for _, ped in ipairs(j.tellers) do
      if Nb.DOES_ENTITY_EXIST(ped) then
        N.SET_BLOCKING_OF_NON_TEMPORARY_EVENTS(ped, false)
        N.TASK_COWER(ped, -1)
      end
    end
    for _, ped in ipairs(j.ours) do if Nb.DOES_ENTITY_EXIST(ped) then N.SET_PED_AS_NO_LONGER_NEEDED(native.ref(ped)) end end
    local got = (j.stage == "vault" or ok) and j.loot or 0
    if j.vault_open then got = got + j.vault_loot end
    if got > 0 then
      cooldown[j.id] = game.time() + config.bank_cooldown_minutes * 60000
      R.last_was_plan = j.planned
      take_hot(got, BANKS[j.bank][1] .. (j.vault_open and " (and the vault)" or ""), j.planned)
    else
      notify("The job is off")
    end
  elseif j.kind == "truck" then
    if ok and truck then
      N.SET_VEHICLE_DOOR_OPEN(truck.vehicle, 2, false, false)
      N.SET_VEHICLE_DOOR_OPEN(truck.vehicle, 3, false, false)
      take_hot(truck.loot, "Cash truck", false)
      release_truck()
    end
  end
end
R.end_job = end_job

local function job_update()
  local t = game.time()
  local p = me()
  if Nb.IS_ENTITY_DEAD(p) then end_job(false) return end
  local px, py = Nv.GET_ENTITY_COORDS(p, true)
  local frac = math.min(1.0, (t - job.started) / (job.ends - job.started))
  if job.kind == "atm" then
    if dist2(px, py, job.x, job.y) > 3 * 3 then notify("You walked away from the ATM") end_job(false) return end
    ui.bar("CRACKING THE ATM", frac, 0.425, 0.90)
  elseif job.kind == "bank" then
    if dist2(px, py, job.x, job.y) > 25 * 25 then end_job(false) return end
    -- Police: more of them the longer you stay after the alarm.
    if job.alarm then
      local extra = math.floor((t - job.alarm_t) / (config.escalate_seconds * 1000))
      if extra > (job.escalated or 0) then job.escalated = extra wanted(alarm_stars() + extra) end
    elseif job.quiet and (t >= job.alarm_at or Nb.IS_PED_SHOOTING(p)) then
      raise_alarm(Nb.IS_PED_SHOOTING(p) and "Shots fired: the alarm is ringing." or "A teller hit the alarm.")
    end
    if job.stage == "vault" then
      if vault_update(t) then end_job(true) end
      return
    end
    ui.bar("FILLING THE BAGS", frac, 0.425, 0.90)
    if job.quiet and not job.alarm then
      ui.text("Quiet so far", 0.5, 0.83, {centre = true, scale = 0.35, outline = true, colour = {120, 220, 120, 255}})
    end
    -- Tellers with nobody covering them stop cooperating (only after a grace period).
    local covered = Nb.IS_PLAYER_FREE_AIMING(player()) or R.test_covering or crew_covering(job.x, job.y)
    if t - job.started > 4000 and not covered then
      job.uncovered = (job.uncovered or 0) + Nf.GET_FRAME_TIME()
      if job.quiet and not job.alarm and job.uncovered > 2.0 then raise_alarm("A teller hit the alarm.") end
      if job.uncovered > 6.0 then notify("~r~You lost control of the room~s~") end_job(false) return end
      ui.text("Keep the room covered (aim)", 0.5, 0.86, {centre = true, scale = 0.35, outline = true})
    end
    if t >= job.ends then
      if job.vault then start_vault() else end_job(true) end
    end
    return
  elseif job.kind == "truck" then
    if not at_truck_back() then notify("You left the back doors") end_job(false) return end
    ui.bar("BREAKING IN", frac, 0.425, 0.90)
  end
  if t >= job.ends then end_job(true) end
end

local lie_low_at = 0
local function update()
  local p, pl = me(), player()
  if job then job_update() end
  -- Hot money: kept when the police are lost, gone on death or arrest.
  if hot > 0 then
    if Nb.IS_ENTITY_DEAD(p) or Nb.IS_PLAYER_BEING_ARRESTED(pl, true) then
      notify("~r~The money is gone~s~")
      hot, hot_from_plan = 0, false
      if R.last_was_plan then call_off() R.last_was_plan = nil end
    elseif N.GET_PLAYER_WANTED_LEVEL(pl) == 0 and not job then
      payout()
    else
      ui.text(string.format("$%d  lose the police", hot), 0.86, 0.75, {scale = 0.4, outline = true, colour = {255, 210, 60, 255}})
      -- (A heavy bag slows you down.)
      if hot >= 100000 and not Nb.IS_PED_IN_ANY_VEHICLE(p, false) then N.SET_PED_MOVE_RATE_OVERRIDE(p, 0.9) end
    end
  end
  -- Aiming at someone: a bank teller starts a bank job; anyone else close is mugged; a witness
  -- drops the phone.
  local aimed = nil
  if Nb.IS_PLAYER_FREE_AIMING(pl) then
    local e = native.ref()
    if Nb.GET_ENTITY_PLAYER_IS_FREE_AIMING_AT(pl, e) and Nb.IS_ENTITY_A_PED(e:int()) then aimed = e:int() end
  end
  if witness then witness_update(aimed) end
  if aimed and is_crew(aimed) then aimed = nil end
  if aimed and not job and not (witness and witness.ped == aimed) then
    local bank = bank_here()
    if bank and not cooling("bank" .. bank) then
      start_bank(bank)
    else
      local x, y = Nv.GET_ENTITY_COORDS(aimed, true)
      local px, py = Nv.GET_ENTITY_COORDS(p, true)
      if dist2(x, y, px, py) < config.mug_range ^ 2 and not mugged[aimed] then mug(aimed) end
    end
  end
  if truck and not job then
    if not Nb.DOES_ENTITY_EXIST(truck.vehicle) then release_truck()
    elseif Nb.IS_ENTITY_DEAD(truck.vehicle) then notify("The truck burned, and the cash with it") release_truck() end
  end
  if plan and plan.car_pending then
    local b = BANKS[plan.bank]
    local px, py = Nv.GET_ENTITY_COORDS(p, true)
    if dist2(px, py, b[2], b[3]) < 200 * 200 then park_getaway() end
  end
  -- Lying low: notoriety fades by one every five minutes with no stars.
  local t = game.time()
  if t >= lie_low_at then
    if lie_low_at > 0 and record.notoriety > 0 and N.GET_PLAYER_WANTED_LEVEL(pl) == 0 then
      record.notoriety = record.notoriety - 1
      save_record()
    end
    lie_low_at = t + 300000
  end
end

--- menu and blips ---------------------------------------------------------------------------------

local main = Menu.new("Robberies", "BANKS, ATMS, TRUCKS")
local planner = Menu.new("Plan a bank job", "")
local bank_names = {}
for i, b in ipairs(BANKS) do bank_names[i] = b[1] end
planner:List("Bank", bank_names, setup.bank, function(_, i) setup.bank = i end)
planner:List("Approach", {"Loud", "Quiet"}, setup.approach, function(_, i) setup.approach = i end)
planner:List("Crew", {"None", "One gunman", "Two gunmen"}, setup.crew, function(_, i) setup.crew = i end)
planner:Toggle("Getaway car", setup.getaway, function(v) setup.getaway = v end)
planner:Toggle("Crack the vault too", setup.vault, function(v) setup.vault = v end)
planner:Action("Set it up", function() Menu.Close() set_up() end)
planner:Action("Call it off", call_off)
main:Submenu("Plan a bank job", planner)
main:Action("Crack this ATM", function() Menu.Close() crack_atm() end)
main:Action("Find a cash truck", find_truck)
main:Action("Break into the truck", function() Menu.Close() break_in() end)
main:Action("Give up the job in progress", function() end_job(false) end)
local rec = Menu.new("Your record", "")
local rows = {rec:Action("", nil), rec:Action("", nil), rec:Action("", nil), rec:Action("", nil)}
local function refresh_record()
  rows[1].label = string.format("Notoriety: %d (%s)", record.notoriety, notoriety_name())
  rows[2].label = string.format("Jobs: %d", record.jobs)
  rows[3].label = string.format("Taken: $%d", record.stolen)
  rows[4].label = string.format("Best haul: $%d", record.best)
end
refresh_record()
main:Submenu("Your record", rec)
R.menus = {main = main, planner = planner, record = rec}

local blips = {}
for _, b in ipairs(BANKS) do
  local bl = N.ADD_BLIP_FOR_COORD(b[2], b[3], b[4])
  N.SET_BLIP_SPRITE(bl, 108)
  N.SET_BLIP_COLOUR(bl, 2)
  N.SET_BLIP_AS_SHORT_RANGE(bl, true)
  N.BEGIN_TEXT_COMMAND_SET_BLIP_NAME("STRING")
  N.ADD_TEXT_COMPONENT_SUBSTRING_PLAYER_NAME("Bank (robbery)")
  N.END_TEXT_COMMAND_SET_BLIP_NAME(bl)
  blips[#blips + 1] = bl
end

function on_stop()
  if job then end_job(false) end
  release_truck()
  clear_witness()
  call_off()
  for _, bl in ipairs(blips) do N.REMOVE_BLIP(native.ref(bl)) end
end

function tick()
  local ok, err = pcall(update)
  if not ok then log("update failed: " .. tostring(err)) end
  Menu.Update(config.menu_key, main)
  if Menu.IsOpen() then refresh_record() end
end

log("Robberies loaded: " .. config.menu_key .. " opens the menu")
