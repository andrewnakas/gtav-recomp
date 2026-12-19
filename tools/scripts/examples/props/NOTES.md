# Prop Placer

Build in the world, an original mod in the spirit of the popular PC map editors.

Install: copy the `props` folder into `scripts/`.

| Key | Does |
|---|---|
| Page Up | menu: pick a prop (ramps, road, industrial, furniture, nature), stop placing, undo, remove the nearest, remove all |
| Keypad 8 / 5 | the prop farther / closer (2-30 m) |
| Keypad 4 / 6 | lower / higher |
| Keypad 7 / 9 | turn |
| Page Down | place it; the next one of the same is ready at once |

The prop being placed is see-through and follows you on the ground. Placed props are frozen
in place, saved (up to 200), and spawn again whenever you are within 300 m, after a restart too.

How it works: `CREATE_OBJECT_NO_OFFSET` with collision off while placing, ground height from
`GET_GROUND_Z_FOR_3D_COORD`; saved as `model,x,y,z,heading` lines in the mod's storage.
`on_stop()` deletes the spawned props (they stay saved).

`props_test.lua` checks every catalogue prop exists in the 360 data, places a ramp, turns it,
reloads the saved list and removes it (`tools/scripts/run_tests.sh ... props`).
