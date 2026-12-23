# World Control

Weather, time and the world's mood, an original mod in the spirit of the popular PC weather and
world scripts.

Install: copy the `world` folder into `scripts/`. F8 opens the menu (also in the controller's
Mods menu).

| Setting | Does |
|---|---|
| Weather | any of the game's 13 weather types, at once or blended over 15 s; "Game's own" gives it back |
| Set the time | jump to any hour |
| Clock | the game's, frozen, x4, x15, or this computer's clock |
| Traffic, parked cars, pedestrians | none, 25%, 50%, 75%, normal |
| Blackout | the city's lights go out |
| Riots | everyone fights everyone |
| Wind | calm to storm |
| Gravity | normal, low, very low, none |
| Sea | the game's, flat calm, calm, rough, huge swells |
| Changing weather | off, or the weather moves on every 3, 8 or 20 minutes, the way the sky does: clear to clouds, overcast, rain, thunder, clearing... |
| Lightning | a strike now |
| Scenes | one pick sets weather, hour, traffic, people, lights, riots, wind and sea: stormy night, snowy morning, ghost town, rush hour, blackout chaos, golden hour, foggy dawn |

Every setting is remembered and applied again at the next start. "Everything back to the
game's" resets them; turning the mod off (`on_stop`) gives the game its weather, clock, lights,
riots, gravity and sea back.

`world_test.lua` checks weather from the menu, the hour, frozen, fast and synced clocks, the sea,
the weather moving on, lightning, the scenes, the other switches and the reset (`tools/scripts/run_tests.sh ... world`).
