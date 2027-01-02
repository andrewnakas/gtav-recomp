-- testkit.lua: shared by the unattended tests (run_tests.sh copies it into scripts/lib).
local M = {}

-- Waits until the save is loaded and the runner's input script has stopped pressing A (it presses
-- A every 2 s to get past the save prompts, and A also selects items in mod menus).
function M.ready(quiet_ms)
  quiet_ms = quiet_ms or 5000
  while Nb.GET_IS_LOADING_SCREEN_ACTIVE() or not Nb.IS_SCREEN_FADED_IN() do wait(500) end
  local last = game.time()
  while game.time() - last < quiet_ms do
    if pad.down("A") then last = game.time() end
    wait(0)
  end
end

-- Moves the player to the airport's open tarmac: on the save's street, traffic, walls and slopes
-- decide how tests of peds and cars end.
function M.open_ground()
  local p = N.PLAYER_PED_ID()
  N.SET_ENTITY_COORDS(p, -1336.0, -3044.0, 13.9, false, false, false, true)
  N.SET_ENTITY_HEADING(p, 150.0)
  wait(6000)
end

return M
