# Photo Mode

A free camera for screenshots, an original mod in the spirit of the popular PC freecam and photo
mode scripts.

Install: copy the `photo` folder into `scripts/`.

| Key | Does |
|---|---|
| Numpad Enter | start / leave photo mode (also in the controller's Mods menu, RB + D-pad Right) |
| move, look | fly and turn the camera (keyboard and mouse, or the sticks) |
| jump / duck | up / down; sprint is faster |
| F10 | screenshot (the runtime's own key; `logs/shots`) |

Its menu (opened with it from the Mods menu): freeze time, 13 filters (the game's own camera and
phone filters), field of view 20-100, roll, camera speed, HUD on or off. The camera stays within
200 m of the player, where the world is loaded. The player doesn't move meanwhile.

How it works: a scripted camera driven from the game's move and look controls, read with all
controls disabled so the player stands still; freeze time is `SET_TIME_SCALE(0)`. Leaving, or the
mod stopping (`on_stop`), destroys the camera and puts time and the filter back.

`photo_test.lua` checks the camera starts where the game's was, freeze time stops the game clock,
a filter can be picked and leaving restores everything (`tools/scripts/run_tests.sh ... photo`).
