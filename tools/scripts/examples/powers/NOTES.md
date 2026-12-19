# Superpowers

An original mod covering the most-downloaded PC "superhero" scripts (flight, super jump, super
speed, force push, super punch), written for this host. No characters or names from those mods.

Install: copy the `powers` folder into `scripts/`.

| Key | Does |
|---|---|
| Numpad / | menu: a switch per power (remembered), take off / land, force push |
| Numpad * | take off / land |
| Numpad - | force push: peds and cars within 18 m fly away |

Flying uses the game's own controls, so it works the same on keyboard and controller: move flies
where the camera looks, sprint is faster, jump climbs, duck sinks; sinking onto the ground lands.

- Super jump: the game's super jump every frame, and no fall damage (the health you had when you
  left the ground comes back when you land; no ragdoll in the air).
- Super speed: the fastest sprint multiplier the game allows (1.49) plus a push forward while
  sprinting.
- Super punch: a ped you hit in melee is thrown.
- Bulletproof and fireproof (on by default): explosions too; cars and falls still hurt.

How it works: flight turns the ped's gravity off and sets its velocity from the camera
(`GET_GAMEPLAY_CAM_ROT`) and the move controls (30, 31, 21, 22, 36), with the skydive pose. Force
push ragdolls peds and applies an impulse to everything in the world's ped and vehicle pools
within the radius. Keyboards without a numpad: change the keys in `config` at the top of
`main.lua`, or use the menu (also in the controller's Mods menu).

`powers_test.lua` checks take-off, hovering, landing, force push and a 25 m fall
(`tools/scripts/run_tests.sh ... powers`).
