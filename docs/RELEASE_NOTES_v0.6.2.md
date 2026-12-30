**GTA V on Windows, Linux and Mac, plus iPhone and Android, from your own Xbox 360 copy: 0.6.2.**

(Draft: 0.6.2 is not out yet. These notes collect what is on max-perf for it.)

## New: Lua mods

The game now runs Lua mods that call its own script commands, the way ScriptHook V mods do on PC,
on every platform, phones included. The script host is by [@pm-rxtech](https://github.com/pm-rxtech) (#107).

- **Install a mod**: put its folder (with `main.lua`) in the `scripts` folder next to the game (Mac:
  the game folder; Android: `Android/data/<the app>/files/scripts`; iPhone: the app's Documents).
- **24 example mods, all off**, in `mods-examples/`: Mods Trainer, Speedometer, Simple Fuel,
  Zombies, Beat Patrol, Pursuit, Escort, Chaos (116 of Chaos Mod V's effects), Vehicle Controls
  (indicators, seatbelt, cruise control), Superpowers (flight, super jump, force push), Action
  Moves (bullet time, shoot-dodge), Persistent Vehicles, Turf Wars, Side Jobs (taxi, paramedic,
  towing, firefighter, deliveries, flight school, train driver), First Person, Photo Mode, Prop
  Placer, Street Races, Robberies (banks, ATMs, cash trucks), Emotes, Survival Needs, Car Dealer,
  Pet Companion and World Control. Copy a folder into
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
- Opening the pause menu no longer crashes the game at random (#22). The menu renders a small picture
  into memory it gives back at once; the renderer's copy of it arrived a frame later and could
  overwrite whatever the game had put there since. Such late copies are now dropped.
- Mac: opening a new version of the app over an installed game builds the game code again for it from
  the installed files, as on Windows and Linux (no discs, a few minutes).
- Mac, iPhone and Windows: the guard for cleared game objects (#3) reads the right address for
  objects in the top memory range.
- The picture keeps its 16:9 shape on MacBook, 16:10 and ultrawide screens, with black bars, instead of
  being stretched. "Keep 16:9 picture" in the settings menu (F1) turns that off.
- Mouse look: slow movements no longer disappear in the stick's deadzone, equal movements turn the
  camera equally sideways and up/down, and the speed no longer depends on the frame rate. The saved
  sensitivity goes back to 1 once, because values raised to get past the deadzone would be far too fast.
- Mac: the picture is set up again when the screen changes size after a fullscreen switch. Before,
  every switch left the old picture surface behind, and the window could stay one solid colour.
- The game no longer crashes on the way out when it ends by itself.
- Mac: the sound follows the Mac's output device. When headphones connected and took over at once
  (AirPods coming back, for example), the game often missed it and kept playing on the speakers
  while every other app played in the headphones, until it was restarted; if that device then went
  away, the sound stopped. The game now checks the output device every second and moves its sound
  within about 2 s. `--audio_follow_output=false` turns this off.
