-- props_test.lua: checks Prop Placer: every catalogue prop exists in the 360 data, placing,
-- saving, spawning again after a reload, and removing. Needs --gtav_scripts_test=true.
require("testkit").ready()  -- save loaded, and the runner has stopped pressing A (it selects in menus)

local P = require("props_shared")
local failures = 0
local function check(name, ok, detail)
  if not ok then failures = failures + 1 end
  log((ok and "PASS " or "FAIL ") .. name .. (detail ~= nil and (": " .. tostring(detail)) or ""))
end
local function press(k) key.inject(k, true) wait(0) wait(0) key.inject(k, false) wait(150) end
local function wait_until(f, ms)
  local t0 = game.time()
  while game.time() - t0 < ms do if f() then return true end wait(50) end
  return f()
end

wait(3000)
check("prop placer is running", P.menus ~= nil)
if not P.menus then log("props test done: 1 failure(s)") return end
local used = {"CREATE_OBJECT_NO_OFFSET", "SET_ENTITY_COLLISION", "GET_GROUND_Z_FOR_3D_COORD", "SET_ENTITY_ALPHA",
  "RESET_ENTITY_ALPHA", "IS_MODEL_IN_CDIMAGE", "DELETE_OBJECT", "SET_ENTITY_COORDS_NO_OFFSET", "FREEZE_ENTITY_POSITION"}
local missing = {}
for _, n in ipairs(used) do if not native.exists(n) then missing[#missing + 1] = n end end
check("every command Prop Placer uses exists", #missing == 0, table.concat(missing, " "))
local absent = {}
for _, cat in ipairs(P.catalogue) do
  for _, item in ipairs(cat[2]) do
    if not Nb.IS_MODEL_IN_CDIMAGE(joaat(item[2])) then absent[#absent + 1] = item[2] end
  end
end
check("every catalogue prop is in the game", #absent == 0, table.concat(absent, " "))

-- Start clean (a saved layout from an earlier run is kept aside and put back).
local before = P.saved
for i = #P.props, 1, -1 do P.remove(i) end

check("a ramp floats in front", P.start_placing("Stunt ramp", "prop_mp_ramp_03") and P.placing() ~= nil)
local ghost = P.placing() and P.placing().handle
wait(500)
key.inject("Keypad 7", true) wait(500) key.inject("Keypad 7", false)
check("Keypad 7 turns it", P.placing() and math.abs(P.placing().heading - Nf.GET_ENTITY_HEADING(N.PLAYER_PED_ID())) > 10.0)
press(P.config.place_key)
check("Page Down places it", #P.props == 1 and P.props[1].handle == ghost)
check("the next ramp is ready", P.placing() ~= nil and P.placing().handle ~= ghost)
P.stop_placing()
check("it is solid and stays", ghost and Nb.DOES_ENTITY_EXIST(ghost) and P.placing() == nil)

-- Saved: forget everything and load from storage, the way a restart does.
local saved = P.saved
check("it is saved", saved:find(",") ~= nil, saved)
P.reload(saved)
check("a reload reads it back", #P.props == 1 and P.props[1].handle == nil)
check("it spawns again nearby", wait_until(function() return P.props[1].handle ~= nil and Nb.DOES_ENTITY_EXIST(P.props[1].handle) end, 6000))
local i, d = P.nearest()
check("the nearest prop is that one", i == 1 and d < 30.0, d)
P.remove(1)
check("removing deletes and forgets it", #P.props == 0 and P.saved == "")

P.reload(before)  -- (the mod's own saved file was never touched: the test's calls write the test's storage)
log("props test done: " .. failures .. " failure(s)")
