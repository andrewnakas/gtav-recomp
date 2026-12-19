# Action Moves

An original mod covering the popular PC "bullet time" and "ragdoll" scripts, written for this host.

Install: copy the `action` folder into `scripts/`.

| Key | Does |
|---|---|
| = | menu (also in the controller's Mods menu: RB + D-pad Right) |
| . | bullet time on / off: the world runs at 30% while the meter lasts (8 s); it refills in 20 s |
| , | ragdoll; hold the key to stay down |

Jumping while aiming slows time for 1.6 s by itself (shoot-dodge), without using the meter. The
menu turns that off, hides the meter and turns off the red tint.

How it works: `SET_TIME_SCALE` with a timecycle tint; the meter runs on real time (`game.time()`),
so it drains the same at any frame rate. The mod's `on_stop()` puts the time scale back when it is
turned off, reloaded or stopped by an error. Ragdoll is `SET_PED_TO_RAGDOLL`, kept going with
`RESET_PED_RAGDOLL_TIMER` while the key is held.

`action_test.lua` checks the time scale against the game clock, the meter and the ragdoll
(`tools/scripts/run_tests.sh ... action`).
