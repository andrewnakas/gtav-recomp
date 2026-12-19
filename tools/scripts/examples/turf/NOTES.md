# Turf Wars

An original mod in the spirit of the popular PC gang and turf war scripts.

Install: copy the `turf` folder into `scripts/`.

| Key | Does |
|---|---|
| \ | menu: start or give up a war, every zone and who holds it (choosing one sets a waypoint) |
| / | start a war in the rival zone you are standing in |

- Nine zones, circles on the map in their gang's colour: the Families (Grove Street), the Ballas
  (Davis, Strawberry), the Vagos (Rancho, Cypress Flats, El Burro Heights) and The Lost (East
  Vinewood, Sandy Shores, Stab City).
- A war is three waves of the zone's gang: 4, 5 and 6 of them, with pistols, then SMGs, then
  rifles, more armour and better aim each time. Clear them all to take the zone; dying or running
  more than twice the zone's size away loses the war.
- Your zones are green, remembered, and pay $500 each every 6 minutes (to the character you are
  playing: this changes your save, as buying something would).
- Coming into one of your zones, there is a 1 in 4 chance (at most every 10 minutes) its old gang
  comes back for it: one hard wave; lose it and the zone is theirs again.

How it works: the attackers go into a `TURF_ENEMY` relationship group that the player's group
hates both ways (the game's own gang groups are left alone, so ambient gang members don't change),
with `TASK_COMBAT_PED` on the player. Turning the mod off mid-war releases them (`on_stop`).

`turf_test.lua` takes Davis (it clears the waves itself) and checks the capture, the save and the
income (`tools/scripts/run_tests.sh ... turf`).
