# Vehicle Controls

An original mod covering what the most-downloaded PC "vehicle controller", "indicators",
"seatbelt" and "cruise control" scripts do, written for this host.

Install: copy the `vehicle` folder into `scripts/`.

| Key | Does |
|---|---|
| 0 | menu (also in the controller's Mods menu: RB + D-pad Right) |
| Numpad 1 / 3 | left / right indicator; turns itself off after a turn of 70 degrees |
| Numpad 2 | hazard lights |
| Numpad 0 | seatbelt (on by default, remembered); unbuckled you can go through the windscreen, and a chime plays when you drive off |
| Numpad . | engine off / on: it stays off until you turn it on again |
| Numpad + | cruise control at the current speed (over 18 km/h); the brake, a crash or a jump cancels it, accelerating past it sets a new speed |

The menu also opens and closes each door, the hood and the trunk, rolls windows down and up, and
sets the interior light, the headlights (automatic, off, on), the high beams, the convertible
roof and the radio.

How it works: indicators are `SET_VEHICLE_INDICATOR_LIGHTS`, the seatbelt is ped config flag 32
(can fly through the windscreen), and cruise control tops the car's speed up with
`SET_VEHICLE_FORWARD_SPEED` while the accelerator (control 71) is up. Keyboards without a
numpad: change the keys in `config` at the top of `main.lua`, or use the menu.

`vehicle_test.lua` spawns a car and checks each control (`tools/scripts/run_tests.sh ... vehicle`).
