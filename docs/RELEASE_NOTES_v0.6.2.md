**GTA V on Windows, Linux and Mac, plus iPhone and Android, from your own Xbox 360 copy: 0.6.2.**

(Draft: 0.6.2 is not out yet. These notes collect what is on max-perf for it.)

## New: Lua mods

The game now runs Lua mods that call its own script commands, the way ScriptHook V mods do on PC,
on every platform, phones included. The script host is by [@pm-rxtech](https://github.com/pm-rxtech) (#107).

- **Install a mod**: put its folder (with `main.lua`) in the `scripts` folder next to the game (Mac:
  the game folder; Android: `Android/data/<the app>/files/scripts`; iPhone: the app's Documents).
- **Seventeen example mods, all off**, in `mods-examples/`: Mods Trainer, Speedometer, Simple Fuel,
  Zombies, Beat Patrol, Pursuit, Escort, Chaos (116 of Chaos Mod V's effects), Vehicle Controls
  (indicators, seatbelt, cruise control), Superpowers (flight, super jump, force push), Action
  Moves (bullet time, shoot-dodge), Persistent Vehicles, Turf Wars, Side Jobs (taxi, paramedic),
  First Person, Photo Mode and Prop Placer. Copy a folder into
  `scripts/` to play it; its `NOTES.md` lists the keys. Every mod menu works with keyboard, mouse,
  controller (RB + D-pad Right opens the Mods menu) and touch.
- **Mods page** in the settings menu: every mod's state, cost per frame and last error, on/off,
  reload, a button that opens the mod's own menu, and a Lua console on computers.
- **Safe**: mods can't touch files or run programs; a mod that errors, loops without waiting or uses
  too much memory stops alone; one mod can't break another; a mod that crashes the game is turned off
  at the next start and the game says so.
- **For mod authors**: [docs/SCRIPTING.md](https://github.com/andrewnakas/gtav-recomp/blob/max-perf/docs/SCRIPTING.md):
  mod folders and `mod.ini` (name, version, requires), hot reload, built-in libraries (menus, world
  queries, ScriptHook V .NET-style helpers, game events, drawing), `storage`, sounds, controller and
  touch input, and editor autocomplete in `types/`.
- Mods cost nothing when none are installed: the host doesn't start.

## Fixes

- Character portraits no longer turn up on road decals or hair after the game reuses their memory
  (#137, #24, #89): written-back render targets are checked for CPU overwrites again.
