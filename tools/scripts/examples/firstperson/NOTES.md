# First Person

A first-person view for the Xbox 360 game, which never had one (first person came with the later
releases). An original mod.

Install: copy the `firstperson` folder into `scripts/`.

| Key | Does |
|---|---|
| - | first person on / off (remembered) |
| Shift + - | menu: field of view (50-90), on foot, in vehicles, head bob |

The camera sits at the player's eyes (the head bone, 15 cm forward) and turns with the game's own
camera every frame, so looking, aiming and shooting work as usual with mouse or stick. In
vehicles it is the driver's view. The menu is also in the controller's Mods menu.

How it works: a scripted camera (`CREATE_CAM`, `RENDER_SCRIPT_CAMS`) placed from
`GET_PED_BONE_COORDS` and `GET_GAMEPLAY_CAM_ROT`, with a 5 cm near clip. `on_stop()` destroys it,
so turning the mod off never leaves the game looking through a dead camera.

Known limits: the game draws its third-person crosshair and aims from its own camera, which is a
little behind and above the eyes, so very close targets are hit slightly off the crosshair; and
the player's own head can be clipped when looking straight down.

`firstperson_test.lua` checks the camera turns on, sits at the head, follows the game's camera,
honours "in vehicles" and turns off (`tools/scripts/run_tests.sh ... firstperson`).
