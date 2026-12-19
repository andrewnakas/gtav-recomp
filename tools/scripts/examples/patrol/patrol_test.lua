-- Unattended test of Beat Patrol (--gtav_scripts_test=true).
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)
local P = require("patrol_state")
local function check(name, ok, detail) log((ok and "PASS " or "FAIL ") .. name .. (detail ~= nil and (": " .. tostring(detail)) or "")) end
local function press(k, n) for _ = 1, n or 1 do key.inject(k, true) wait(0) wait(0) key.inject(k, false) wait(150) end end
local function me() return N.PLAYER_PED_ID() end
local function spawn_ped(model, dx, dy)
  local h = joaat(model) N.REQUEST_MODEL(h) while not Nb.HAS_MODEL_LOADED(h) do wait(0) end
  local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), dx, dy, 0.0)
  return N.CREATE_PED(4, h, x, y, z, 0.0, false, false)
end

wait(6000)
local before = N.GET_ENTITY_MODEL(me())
press("F12") press("Return")                          -- menu: "Go on duty"
wait(3000)
check("on duty via the menu", P.on_duty == true)
check("officer model", N.GET_ENTITY_MODEL(me()) == joaat("s_m_y_cop_01"), N.GET_ENTITY_MODEL(me()))
check("loadout (stun gun)", Nb.HAS_PED_GOT_WEAPON(me(), joaat("WEAPON_STUNGUN"), false))
check("wanted level held at 0", N.GET_PLAYER_WANTED_LEVEL(N.PLAYER_ID()) == 0)

P.api.request_backup()
wait(500)
check("backup unit spawned", P.units[1] and Nb.DOES_ENTITY_EXIST(P.units[1].ped), #P.units)

-- Traffic stop on a car right ahead.
local h = joaat("PRIMO") N.REQUEST_MODEL(h) while not Nb.HAS_MODEL_LOADED(h) do wait(0) end
local d = joaat("a_m_y_business_01") N.REQUEST_MODEL(d) while not Nb.HAS_MODEL_LOADED(d) do wait(0) end
local x, y, z = Nv.GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS(me(), 0.0, 12.0, 0.0)
local car = N.CREATE_VEHICLE(h, x, y, z, Nf.GET_ENTITY_HEADING(me()), false, false)
local driver = N.CREATE_PED_INSIDE_VEHICLE(car, 4, d, -1, false, false)
P.api.start_traffic_stop(car, driver)
check("traffic stop selected", P.stop and P.stop.state == "selected")
press("T")                                    -- signal it
wait(1500)
check("driver reacts to the signal", (P.stop and P.stop.state == "pulling over") or P.pursuit ~= nil,
      P.stop and P.stop.state or (P.pursuit and "fled" or "none"))
if P.pursuit then P.pursuit = nil end
P.stop = nil

-- Pursuit, surrender, cuff.
local suspect = spawn_ped("g_m_y_mexgoon_01", 3.0, 3.0)
P.api.start_pursuit({suspect})
wait(1000)
check("pursuit started", P.pursuit ~= nil and #P.pursuit.suspects == 1)
P.api.surrender_ped(suspect)
wait(500)
check("suspect surrendered", P.pursuit and P.pursuit.suspects[1].state == "surrendered")
P.api.cuff(suspect)
wait(500)
check("suspect cuffed and following", #P.prisoners == 1 and Nb.IS_PED_CUFFED(suspect), #P.prisoners)
wait(3000)
check("pursuit ends after the arrest", P.pursuit == nil)

-- A call: offer, accept with Y.
local offered = P.api.offer_call("assault")
check("call offered", offered and P.offer ~= nil)
press("Y")
wait(300)
check("call accepted with Y", P.call ~= nil and P.offer == nil)

-- Off duty through the menu (last item).
press("F12") press("Up") press("Return")
wait(3000)
check("off duty, model restored", not P.on_duty and N.GET_ENTITY_MODEL(me()) == before, N.GET_ENTITY_MODEL(me()))
log("patrol test done")
