# LeFix Simple Fuel -> the fuel mod

Port of LeFix Simple Fuel (C++, ScriptHook V). Source: https://github.com/ikt32/gta5-simplefuel

## License
Simple Fuel is GPL-3.0, and so is this port (a derivative work). The changes are listed below.

## Install / run
- copy the `fuel` folder into `scripts/` (its `lib/fuel_shared.lua` comes with it) (needed by the test and by
  speedo.lua's fuel gauge; fuel.lua also runs without it).
- F2 opens the menu. In a car at a station: Space (INPUT_VEH_HANDBRAKE, the original's control) or menu
  "Refuel here". On foot with the jerry can facing a car: hold E (INPUT_CONTEXT) or menu "Refuel with jerry can".
  Phones: "Touch button (F)" in the menu or `touch_button = true`.
- Test: `fuel_test.lua` -> `scripts/`, `--gtav_scripts_test=true`, run alone.

## Ported
- Consumption formula `0.05 + 0.95*sqrt(rpm*throttle)` (x0.666 below critical), fuel time setting,
  ran-out notification, random start level 33-100%.
- Refuelling: realistic (stopped, 6 l/s) or instant, input modes Auto/Once/Hold, last-percent fill,
  pay per litre from SPn_TOTAL_CASH of the current character.
- Jerry can: same checks (equipped, ammo, closest car within 3 m, facing cos >= 0.6, not full), same
  animations (weapon@w_sp_jerrycan intro/fire/outro) and ammo use (4500 per 20 l, 30% station speed).
- Station list (settings_stations.ini, 28 stations), blips Off/On/Auto, nearest station by travel
  distance with flashing blip + GPS route when low, low-fuel sound (Virus_Eradicated) with interval,
  low-fuel notification, create/remove station (this session only), fuel bar with position/size settings.

## Changed (no memory access)
- Fuel level is Lua state per vehicle handle (`fuel_shared.vehicles`), validated by model, pruned when the
  vehicle is gone. Tank size comes from the vehicle class (motorbike 15 l ... commercial 200 l); a few known
  electric models and cycles/boats/aircraft/trains have no tank.
- RPM is estimated from speed / GET_VEHICLE_ESTIMATED_MAX_SPEED, throttle from INPUT_VEH_ACCELERATE (brake/reverse
  counts half); a passenger's car counts as half throttle while moving.
- Empty tank: SET_VEHICLE_ENGINE_ON(false) every frame + SET_VEHICLE_UNDRIVEABLE(true) until refuelled
  (the original relies on the game stalling at fuel 0).
- "Refuel on repair" is gone (repairs don't touch the Lua level). Settings are a table at the top, no INI.
- Menu actions "Refuel here" / "Refuel with jerry can" added so touch-only devices can refuel.

## Helpers added inside the mod
`has`, `notify`/`replace_note`/`remove_note` (feed handles), `help`, `control_pressed` (enabled or disabled
control), `guard_menu` and `touch_button` (as in zombies/NOTES.md), `try`/`report`.

## To verify in game
Blip sprite 361 in the 2014 build, `~INPUT_...~` tokens in help text, CALCULATE_TRAVEL_DISTANCE_BETWEEN_POINTS
results, STAT_SET_INT cash change.
