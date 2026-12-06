# Beat Patrol

An original police-duty mod for the Lua host, written for this project: the code, name, text, keys
and design are its own. It follows the general shape of the police-duty genre (go on duty, calls,
traffic stops, pursuits, arrests) but uses no code, text or assets from other police mods.

Install: `beat_patrol.lua` goes in `scripts/` and `lib/patrol_state.lua` in `scripts/lib/`.
`patrol_test.lua` is the unattended test, which needs `--gtav_scripts_test=true`.

What's in (MVP):
- On and off duty at 8 station markers, or from the F12 menu. Going on duty swaps in the police
  model, joins the COP group, holds the wanted level at 0, turns off cop dispatch, gives a loadout
  and armour, and spawns a patrol car. Going off duty restores all of it and shows a summary.
- Dispatch calls every 90-240 s (stolen vehicle, pursuit in progress, assault), with offer, accept
  (Y) or decline (U), an area blip and route, scene set-up on approach, a 10-minute timeout, and
  cleanup.
- Traffic stops: select the car ahead (T), signal it (siren or T), then it complies
  or flees based on hidden traits. Walk-up menu: questions, ID, plate, step out, frisk, ticket,
  arrest, release.
- Pedestrian stops: Y next to a ped on foot.
- Pursuits:
  - Suspects flee and bail out of wrecked or stopped cars.
  - Blips flash when visual contact is lost, and suspects escape after 75 s out of sight.
  - Surrender when stunned, hurt or held at gunpoint (aim and hold Y).
- Backup units that chase the suspect or drive to the player, and can be dismissed.
- Arrests: cuff, the suspect follows, Y puts them in a rear seat, and driving to the nearest
  station books them.

Tested in game (Apple M5): 14/14 checks in patrol_test.lua.

Later, from the spec: shots-fired, suspicious-person and DUI calls; ambulance, coroner, tow and
transport units; an air unit; a vehicle search with a progress bar; a records panel; ambient
incidents; and pursuit tactics and lethal-force toggles.
