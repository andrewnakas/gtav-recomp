# Persistent Vehicles

An original mod in the spirit of the popular PC "persistence" scripts: the cars you save stay
where you left them, across sessions.

Install: copy the `persist` folder into `scripts/`.

| Key | Does |
|---|---|
| ; | menu: each saved car (set a waypoint to it, bring it here, forget it), save / forget |
| ' | save the car you are in, or forget it if it is saved |

- A saved car keeps its model, colours (custom colours too), plate and plate style, upgrades and
  toggles (turbo, xenon, ...), wheel type, window tint, livery, extras and dirt. Upgrades bought
  at a garage are picked up within a few seconds.
- It has a blip on the map, and the game won't clean it up.
- It is put back where you left it when you are within 250 m and taken away (still saved) beyond
  400 m, the way the game streams its own cars. Turning the mod off takes the cars away too, so
  none is doubled when it comes back.
- A saved car that is destroyed is forgotten. Up to 24 cars.

Saved in `scripts/settings/persist.txt` (`storage`), one line per car. The name on the map and
in the menu is the game's own name for the model (`GET_DISPLAY_NAME_FROM_VEHICLE_MODEL`, then the
text label: `GET_FILENAME_FOR_AUDIO_CONVERSATION` is PC's `GET_LABEL_TEXT` on this build).

`persist_test.lua` saves a car with a custom colour and plate, follows it, goes 450 m away and
back, and checks it comes back the same (`tools/scripts/run_tests.sh ... persist`).
