# Lua mods

The game runs Lua 5.4 mods from the `scripts` folder (or the folder in `gtav_scripts_dir`). They call
the game's own script commands (natives), the way ScriptHook V mods do on PC. Turn them all off with
`--gtav_scripts=false`, or one at a time on the settings menu's Mods page.

Where the `scripts` folder is:

| Platform | Folder |
|---|---|
| Windows, Linux | next to `gtav_fast` |
| Mac | in the game folder picked in the setup window (next to its copy of `gtav_fast`) |
| Android | `Android/data/<the app>/files/scripts` (`adb push`, or a file manager that opens `Android/data`) |
| iPhone | the app's `Documents/scripts` (Files app, Finder file sharing) |

- A mod is a folder `scripts/<mod>/` with `main.lua`, or a single file `scripts/<mod>.lua` (see
  [Mod folders](#mod-folders-and-modini)). Each mod runs as its own coroutine on the game's main
  thread, once per frame, inside one of the game's script threads.
- Mods are reloaded when you save their files, and new mods start on their own (checked every
  second).
- A mod error is written to the log (`[script NAME] failed: ...` with a traceback), shown in the
  game's feed and on the Mods page, and stops only that mod.
- A script that runs for more than a second without `wait()` is stopped, so a mistake can't freeze
  the game.
- If the game crashes inside a script command, the next start disables the script that called it
  and says why: a notification, the log, and `scripts/quarantine.txt`. The script comes back when
  its file changes, or when you delete its line. (`scripts/.crash_guard` is a small memory-mapped
  journal of the command in flight, which survives the crash.)
- Scripts can't touch files or run programs. They only get Lua's base, `coroutine`, `string`,
  `table`, `math` and `utf8` libraries, without `io`, `os`, `package` or `debug`. (`storage`
  keeps a few settings for them in one small file each, which they don't name.)
- One mod can't break another: see [Sandbox and limits](#sandbox-and-limits).

## Mod folders and mod.ini

```
scripts/
  mymod/
    main.lua        the mod (or mymod.lua, or the file mod.ini names with main = ...)
    mod.ini         optional: name, version, author, ...
    lib/            optional: the mod's libraries (require("x") finds lib/x.lua here first)
    sounds/         optional: sound.play("x.wav") finds sounds/x.wav here first
  single.lua        a single-file mod works too
  lib/              libraries for every mod (a file here replaces a built-in one)
  sounds/           sounds for every mod
  settings/         storage files (written by the game)
  mods.ini          mods turned off (written by the Mods page)
  quarantine.txt    mods that crashed the game (written by the game)
```

`mod.ini` (every line optional):

```ini
name = My Mod
version = 1.2
author = me
description = What it does, shown on the Mods page.
requires = fuel, speedo   ; mods that must run too: they start first, and this one waits for them
api = 2                   ; the host API version it needs (game.api()); an older game won't start it
main = start.lua          ; the file that runs, if not main.lua
```

- A mod's id is its folder name (or the file name, `single.lua`); logs, `storage`, `script_name()`
  and the Mods page use it.
- A mod is reloaded when any `.lua` file in its folder, or its `mod.ini`, changes. A changed library
  (any `lib/` folder) reloads every mod.
- `require("name")` looks in the mod's own `lib/`, then `scripts/lib/`, then every other mod's
  `lib/`, then the built-in libraries (`menu`, `query`, `shvdn`, `events`, `ui`: built into the
  game, so a mod needs nothing else on any platform). A library is loaded once and shared by name:
  two mods that require `fuel_shared` get the same table, which is how mods share state.
- `scripts/mods.ini` lists mods that are turned off (`mymod = off`). The Mods page writes it; it can
  also be edited by hand.

## The Mods page and the console

The settings menu (F1; controller RB + Back; phones: the Menu button) has a **Mods** section:

- every mod with its state (`running`, `waiting`, `finished`, `stopped`, `crashed`, `off`, `needs
  ...`), its time per frame, its last error, and (hovered) its description, author, peak time and
  script commands per frame;
- a box to turn each mod on or off (remembered in `mods.ini`), a Reload button per mod, Reload all,
  Retry crashed mods (clears the quarantine), and Lua memory in use;
- a **Menu** button on each running mod that has a `menu.lua` menu: it closes the settings menu and
  opens the mod's own, as its key would (handy on phones and for mods whose key you forgot);
- on computers, a **Lua console**: a line of Lua runs on the next game frame with the mods' API,
  as its own coroutine (so `wait()` works); expressions show their value, `print()` shows here,
  Up/Down go through the history. `--gtav_scripts_console=false` hides it.

While the settings menu is open, mods see no keys, mouse buttons or controller input.

## Sandbox and limits

- Every mod (and library, and console line) has its own globals: `_G` is the mod's own table, and the
  shared libraries (`string`, `math`, `N`, `PLAYER`, `key`, `sound`, ...) are seen through the mod's
  own read-through copy. A mod that replaces `string.format` or `N.PLAYER_PED_ID` changes only its
  own copy. `getmetatable("")` is locked.
- `shared` is one table every mod can read and write, to pass values and functions between mods
  (`shared.chaos_run = chaos_run`). Shared libraries and `events` do the same.
- `load()` takes only Lua source (precompiled chunks can break out of a sandbox), and a loaded chunk
  gets the calling mod's globals.
- Lua memory for all mods together is capped (`--gtav_scripts_memory_mb`, 256 MB). The mod that
  goes over gets a "not enough memory" error and stops; the others keep running.
- A mod that runs for more than a second without `wait()` is stopped.
- `tools/scripts/tests/sandbox_test.lua` checks all of this in the game.

## Example

```lua
-- scripts/night_car.lua: F5 makes it midnight and puts an Adder next to you.
function tick()
  if key.pressed("F5") then
    N.SET_CLOCK_TIME(0, 0, 0)
    local ped = PLAYER.PLAYER_PED_ID()
    local x, y, z = Nv.GET_ENTITY_COORDS(ped, true)
    local model = joaat("adder")
    N.REQUEST_MODEL(model)
    while not Nb.HAS_MODEL_LOADED(model) do wait(0) end
    N.CREATE_VEHICLE(model, x + 3.0, y, z, 0.0, false, false)
    N.SET_MODEL_AS_NO_LONGER_NEEDED(model)
  end
end
```

A script's main chunk runs first. It can loop forever with `wait()` in the loop, ScriptHook style.
If the main chunk returns and the script defines a global `tick` function, `tick` is then called
every frame. `tick` may also `wait()`.

## Calling script commands

Commands are found by name in the game's own command table: the hash is joaat of the lower-case
name, as in the Xbox 360 version. Names are the real command names (for example
`GET_ENTITY_COORDS`). Community placeholder names that start with `_` only work if they are the
real name.

| Call | Returns |
|---|---|
| `N.NAME(...)` | integer (handles, ints, hashes) |
| `Nf.NAME(...)` | float |
| `Nb.NAME(...)` | boolean |
| `Nv.NAME(...)` | x, y, z (Vector3 results) |
| `Ns.NAME(...)` | string (`const char*` results) |
| `PLAYER.NAME(...)`, `ENTITY.NAME(...)`, ... | ScriptHook V namespaces: the type from `native.sig`, otherwise integer |
| `native.call(name_or_hash, ...)` | integer (`callf`, `callb`, `callv`, `calls` for the other types) |

Arguments:
- Lua integers are passed as ints, and Lua floats (`1.0`, `x + 0.5`) as floats.
- Booleans become 0 or 1, `nil` becomes 0, and strings are passed as `const char*`.
- Vector3 arguments are three separate floats.

Write `5.0`, not `5`, for a float argument, or declare the command's types with `native.sig`.

Out parameters (`int*`, `float*`, `BOOL*`, `Vector3*`) use `native.ref()`:

```lua
local z = native.ref()
if Nb.GET_GROUND_Z_FOR_3D_COORD(x, y, 1000.0, z) then log("ground at", z:float()) end
-- also z:int(), z:bool(), z:vec() (three floats); native.ref(1.5) / native.ref(3) set a start value
```

`native.sig("NAME", "r:args")` gives a command its types:
- `r` is the return type: `i`, `f`, `b`, `v`, `s` or `-` (nothing).
- `args` are the argument types, one letter each: `i`, `f`, `b`, `s` or `p` (a `native.ref`).

With a signature, `5` is passed as a float where the command takes a float, and namespace calls
return the declared type. This lets a compatibility file make ScriptHook-style scripts run
unchanged. The game ships no such list.

- `native.exists(name)` is true if this version of the game has the command.
- `native.hash(name)` and `joaat(name)` give the signed 32-bit joaat hash.
- `native.count()` is the number of commands in the table.

A command that this version doesn't have raises a Lua error. The 360 build predates commands added
in later PC updates.

## Finding entities: queries

`require("query")` gives XPath-style queries over the world. The game keeps entities in flat pools,
so the "tree" is the relationships between them: a vehicle's driver and passengers, a ped's
vehicle, and attachments. Results are handles, nearest first.

```lua
local Q = require("query")
Q("//vehicle[@model='police'][@distance < 80]/driver")   -- drivers of nearby police cars
Q("//ped[not(@dead)][@armed][@distance < 30]")            -- armed peds close by
Q("//object[@model='prop_atm_01']")[1]                    -- the nearest ATM
Q("//vehicle[position() <= 3]")                           -- the three nearest vehicles
```

- Kinds: `//ped`, `//vehicle`, `//object`, `//entity`.
- Steps: `/driver`, `/passengers`, `/occupants`, `/vehicle`, `/attached`, `/parent`.
- Filters: `[@attr op value]`, `[@attr]`, `[not(@attr)]`, `[N]`, `[position() <= N]`, where `op` is
  one of `= != < > <= >=`.
- Attributes: `model` (compares by name), `distance`, `health`, `dead`, `armed`, `speed`,
  `x`/`y`/`z`, `heading`, `mission`, `visible`, `player`, `invehicle`.
- Add your own through `Q.attrs.name = function(h) ... end` and `Q.steps.name = function(h) return {...} end`.

## Other functions

| Function | |
|---|---|
| `wait(ms)` / `WAIT(ms)` | pause this script; `wait(0)` = until the next frame |
| `key.down(name)`, `key.pressed(name)`, `key.released(name)` | keyboard state; names as SDL's: `"F5"`, `"A"`, `"Left Shift"`, `"Keypad 5"`, `"Space"`. `pressed`/`released` (here, for the mouse and the controller) compare with what this mod saw when it last ran: a key that went down while the mod was in `wait(ms)` counts as pressed when it next runs, if still held |
| `mouse.pos()` | cursor position, x and y in 0..1 of the window |
| `mouse.down(b)`, `mouse.pressed(b)`, `mouse.released(b)` | `"left"`, `"right"`, `"middle"` (phones: a tap is `"left"`) |
| `mouse.wheel()` | wheel movement this frame (+ up) |
| `mouse.release()`, `mouse.capture()`, `mouse.is_free()` | show the system cursor instead of mouse look (a menu), and give it back |
| `require(name)` | a library, loaded once and shared by name: the mod's `lib/`, `scripts/lib/`, other mods' `lib/`, then built in (`shvdn`, `menu`, `query`, `events`, `ui`) |
| `shared` | one table every mod can read and write (values and functions for other mods) |
| `key.any()` | true while any key is held |
| `key.inject(name, down)` | tests only (`--gtav_scripts_test=true`): press keys for scripts |
| `pad.down(b)`, `pad.pressed(b)`, `pad.released(b)` | controller buttons: `"A"`, `"B"`, `"X"`, `"Y"`, `"LB"`, `"RB"`, `"LT"`, `"RT"`, `"Back"`, `"Start"`, `"LS"`, `"RS"`, `"Up"`, `"Down"`, `"Left"`, `"Right"` (the D-pad) |
| `pad.stick("left"/"right")`, `pad.trigger("left"/"right")` | stick x, y in -1..1 (up is +); trigger 0..1 |
| `pad.connected()`, `pad.inject(b, down)` | a controller is there; tests only: press buttons for scripts |
| `storage.get(key, default)`, `storage.set(key, value)` | settings that last between sessions: strings, numbers, booleans (`nil` removes) |
| `storage.get_shared(...)`, `storage.set_shared(...)` | the same, shared by every script |
| `log(...)` / `print(...)` | a line in the game log, tagged with the script's name |
| `game.frame()`, `game.time()` | the game frame counter; milliseconds since the scripts started |
| `world.peds()`, `world.vehicles()`, `world.objects()` | handles of every ped / vehicle / object in the loaded world (the game's pools; ~0.01 ms) |
| `game.host()` | the long-lived game script the Lua scripts run inside this frame |
| `game.platform()` | `"windows"`, `"linux"`, `"macos"`, `"ios"` or `"android"` (phones: touch only) |
| `game.api()` | the host's API version (2: mod folders, `shared`, events, Mods page); `mod.ini` `api = N` asks for at least N |
| `function on_stop()` | define it in a mod: called once when the mod stops (turned off, reloaded, removed, or an error), to undo what would outlive it: slow motion, a frozen clock, a camera, invincibility. No `wait()` in it |
| `game.mods()` | every mod: `{id, title, version, status, error}` (is another mod running?) |
| `script_name()` | this mod's id: its folder name, or its file name for a single-file mod |

## Sounds

Scripts can play their own WAV files (any rate, 8/16/32-bit, mono or stereo) from the mod's own
`sounds/` folder or `scripts/sounds`:

```lua
sound.play("mymod/hello.wav")                                         -- at once
sound.play("mymod/dispatch.wav", {radio = true, channel = "radio"})   -- over a police radio, after the last radio line
if not sound.playing("radio") then ... end
```

| Function | |
|---|---|
| `sound.play(file, opts)` | plays `scripts/sounds/<file>`; returns an id, or `nil` and why. `opts`: `volume` (1 = as recorded), `channel` (a name: lines on one channel play one after another), `radio` (band-limited, a little distorted, hiss and a squelch before and after: a voice over a police radio) |
| `sound.stop(target)` | stops an id, a channel, or (nothing) every sound |
| `sound.playing(target)` | true while that id or channel plays or has lines waiting (nothing: any sound) |
| `sound.volume(target, v)` | changes the volume as it plays (e.g. by distance, from `tick`) |
| `sound.length(file, opts)` | its length in seconds (with `{radio = true}`: including the squelch) |

Sounds play next to the game's audio at the volume given: the game's volume settings and pause menu don't
apply. To make WAVs on a Mac: `afconvert -f WAVE -d LEI16@22050 -c 1 in.m4a out.wav`.

## Events: game events and messages between mods

`require("events")` (built in) gives game events without polling, and messages between mods. Every
mod gets the same library, so `emit` in one mod reaches handlers in all of them.

```lua
local events = require("events")
events.on("vehicle_entered", function(veh, seat) log("got in", veh, "seat", seat) end)
events.on("wanted_changed", function(level, before) if level > before then ... end end)
events.on("fuel:empty", function(veh) ... end)  -- a message another mod emits
events.emit("mymod:started", 1)                  -- every handler, in every mod, now
```

| Function | |
|---|---|
| `events.on(name, fn)` | a handler; returns a handle |
| `events.once(name, fn)` | a handler that runs once |
| `events.off(handle)` | removes it |
| `events.emit(name, ...)` | calls every handler now; returns how many |
| `events.count(name)` | handlers for an event |

Built-in events, checked once a frame by the game (nothing to call from `tick`): `player_died`,
`player_respawned (ped)`, `character_switched (ped, model, before)`, `vehicle_entered (veh, seat)`
(seat -1 = driver), `vehicle_exited (veh)`, `wanted_changed (level, before)`, `weapon_changed (hash,
before)`, `ped_spawned (ped)` and `vehicle_spawned (veh)` (every 10 frames, only while something
listens), and `frame`. Handlers can't `wait()`; one that raises an error is logged and removed, and a
mod's handlers go when it stops or reloads. Name your own events `mymod:something`.

Libraries can hook the host the same way: a library table with `__frame()` is called once a frame
before the mods run, and `__script_unloaded(id)` when a mod stops.

## Drawing: ui

`require("ui")` (built in) wraps the game's drawing and message commands. Draw calls last one frame:
call them every frame from `tick`.

| Function | |
|---|---|
| `ui.text(s, x, y, opts)` | text at x, y (0..1); `opts`: `scale`, `font`, `colour` {r,g,b,a}, `centre`, `right` (right-align to x), `wrap`, `outline`, `shadow` |
| `ui.rect(x, y, w, h, colour)`, `ui.box(left, top, w, h, colour)` | filled rectangles (centred / from the top left) |
| `ui.bar(label, value, x, y, opts)` | a labelled progress bar, value 0..1 |
| `ui.notify(s, blink)` | a feed message above the map |
| `ui.help(s, beep)` | the help box at the top left (call every frame to keep it) |
| `ui.subtitle(s, ms)` | a subtitle at the bottom |
| `ui.world_to_screen(x, y, z)` | screen x, y of a world position, or nil |
| `ui.text3d(s, x, y, z, opts)` | text at a world position, smaller with distance |

Text takes the game's colour codes (`~r~`, `~g~`, `~b~`, `~y~`, `~s~`).

## Editor autocomplete

`tools/scripts/types/` (in the release: `types/`) has [LuaLS](https://luals.github.io/) files for VS
Code's Lua extension: `gtav_api.d.lua` (the host API) and `natives.d.lua` (the script commands this
build has, by namespace). Add the folder to `"Lua.workspace.library"`.

`natives.d.lua` is made by `tools/scripts/gen_natives.py` from the game's own command table
(`--gtav_scripts_dump_natives=true` writes its hashes to `logs/native_hashes.txt`) and ScriptHook V
.NET's command names (zlib license). It has names only: the public database with argument types has
no license, so nothing made from it ships. For your own use, `gen_natives.py --nativedb natives.json`
also writes typed stubs and `natives_sig.lua` (a `native.sig` for every command): put that in
`scripts/lib/` and the game applies it before the mods (`--gtav_scripts_auto_sigs`).

## Testing mods

`tools/scripts/run_tests.sh RUNTIME_DIR INSTALL_DIR [test ...]` runs each test alone in the game
(headless, muted, a save loaded by pressing A), with the mod it tests, and prints the PASS/FAIL
lines. A test is a script that logs `PASS ...`/`FAIL ...` lines and finally `... test done: N
failure(s)`; it runs with `--gtav_scripts_test=true`, so `key.inject` and `pad.inject` can press
keys and buttons. Tests: each example, `sandbox` (the sandbox and limits), `libs` (events and ui) and
`controller` (the pad and the controller menus).

## Things to know

- Scripts run inside a long-lived game script (`main_persistent`, `main`, the controllers; the list
  is in `gtav_scripts_hosts`), so the entities they create belong to a script that runs all game
  long and aren't cleaned up early. `game.host()` names this frame's host. Release entities you no
  longer need (`SET_ENTITY_AS_NO_LONGER_NEEDED`, `SET_PED_AS_NO_LONGER_NEEDED`, ...).
- Changes a script makes (money, stats, mission flags) are saved with your game. Keep a backup save.
- A command called with wrong arguments can crash the game, exactly as it would on PC.
- Windows reads keys with `GetAsyncKeyState`: letters, digits, `F1`-`F24` and the common named keys.
- `pad` is player 1's controller as the game sees it (every connected pad, with the controller
  remap), read before the game's controls are applied, so it works while a menu disables them. In
  keyboard/mouse mode keys also arrive as pad buttons (Q is RB, E is D-pad Right, Space is A, ...):
  ignore the pad while `key.any()` is true, as `menu.lua` does.
- `storage` writes `scripts/settings/<script>.txt` (and `_shared.txt`) within a second of a
  change. It is the only file a script can write: at most 256 keys, values up to 4 KB.

## Gotchas: cars, objects, cameras and peds

Found while writing a long scripted mission. None of these raise an error: the command works, but not the
way you'd expect.

**Cars**
- `GET_GROUND_Z_FOR_3D_COORD(x, y, from)` returns the first surface below `from`. Near a bridge or an
  elevated road, a start height a few meters up finds the deck: the car is created up there and falls in
  view. Start just above the height you expect and accept the answer only if it is close to it.
- Create a car slightly above the ground, call `SET_VEHICLE_ON_GROUND_PROPERLY`, and
  `FREEZE_ENTITY_POSITION(v, true)` until it should move. Empty script cars on a slope roll away;
  `SET_VEHICLE_HANDBRAKE(v, true)` and a freeze a few seconds later keep a parked one in place.
- Cars about 100 m or more from the player don't move: `SET_VEHICLE_FORWARD_SPEED` and driving tasks do
  nothing out there. Move far cars with `SET_ENTITY_COORDS_NO_OFFSET` while nobody can see them.
- A driven script car in a street whose road nodes are switched off stops nose to nose with others and
  blocks it. Use parked cars there.
- `SET_ENTITY_HEADING` on a sliding car turns it, but it slides on and turns back. To leave a crashed car
  at a chosen angle, turn it to that heading and set it again every frame until it stops.
- A wrecked car with very low engine health catches fire from the first hits. Keep the engine health
  around 250-300 (smoking) and use `SET_ENTITY_PROOFS` for fire and explosions if it must not burn.
- A ped told to enter a particular seat can fail without an error. Try another seat after a few seconds,
  and fall back to `SET_PED_INTO_VEHICLE` when no one is looking.
- Nobody can fire a two-handed weapon from a car seat in this build. Give peds a one-handed gun (a pistol or
  micro SMG) while they're in cars.

**Objects**
- An object created inside an interior that wasn't loaded yet gets no room and isn't drawn when seen from
  inside; `SET_ENTITY_COORDS` also resets the room. Call `FORCE_ROOM_FOR_ENTITY(obj, interior, room_key)`
  after every move, with the interior and room key of a game object in the same room
  (`GET_INTERIOR_FROM_ENTITY`, `GET_ROOM_KEY_FROM_ENTITY`). Check the object's room key is not 0.
- To replace a map object with your own, hide the original with
  `CREATE_MODEL_HIDE_EXCLUDING_SCRIPT_OBJECTS`, create your copy, and `REMOVE_MODEL_HIDE` when done.
- `PLACE_OBJECT_ON_GROUND_PROPERLY` leaves some props floating (one sat 1.2 m up). Find the floor with
  `GET_GROUND_Z_FOR_3D_COORD` from just above the spot and add the model's lowest point from
  `GET_MODEL_DIMENSIONS`. Do it again for every model you swap in.
- A door lock set while the player is outside the door's interior doesn't hold. Set it again while the
  player is inside.
- A ped's position is about 1 m above its feet. Draw markers at the ground's z from
  `GET_GROUND_Z_FOR_3D_COORD`, not at a ped's z, and keep them out of arches and doorways, where they are
  hard to see.

**Cameras**
- A script camera inside a wall or pillar shows the outside world, or just the wall. There is no raycast
  command to check for this (only `IS_SPHERE_VISIBLE`), so place cameras at spots you know are clear, such
  as beside the player, and ease in with `RENDER_SCRIPT_CAMS(true, true, 500, true, false)`.
- A ped moved into place while the camera is already on the spot is seen dropping in. Move peds before
  the camera cuts to them, and only if they are not already near their mark.

**Peds in a fight**
- `IS_PED_SHOOTING` is true only on the frame a shot is fired. Check it every frame.
- A combat task given while the target is inside an interior leaves police standing idle once the target
  comes out. Give it again when the target leaves.
- Police with pistols 70 m away don't fire. Give them rifles, `SET_PED_SEEING_RANGE` of 150 m or more,
  `SET_PED_COMBAT_RANGE(ped, 2)` and `TASK_COMBAT_PED`. A defensive area
  (`SET_PED_SPHERE_DEFENSIVE_AREA`) with `SET_PED_COMBAT_MOVEMENT(ped, 0)` keeps them where you put them.
- Allies get killed quickly as they climb out of a car under heavy fire, whatever their health and armour.
  Make them `SET_ENTITY_INVINCIBLE` until they reach cover, then turn it off.
- Scripted peds in the player's group are moved near the player when they fall behind, onto the nearest
  walking map. Inside an added interior with no walking map that can be the floor of the building above.

## Picking keys

Scripts see every key, but so do the game and the runtime, so a key that is already used does both
things. Taken by default:

- The game's keyboard controls (F1 > Controls; `gtav/src/native/controls.cpp`): WASD, QERFGHCVXZ,
  1-9, Space, Shift, Control, Alt (character wheel), Tab, CapsLock, Return, Backspace, Escape, P,
  arrows, Home, Insert, Delete, PageUp/PageDown, the brackets, Numpad 4-9 (aircraft, submarines)
  and F5-F7 (switch to Michael, Franklin, Trevor).
- The runtime: F1 (settings), F8 (replay), F9 and N (frame dump, ~350 MB each), F10 and M
  (screenshot), F11 (fullscreen).

Free: F2-F4, F12, B, I, J, K, L, O, T, U, Y, End, 0, the other numpad keys (the examples use F2,
F3, F4, F12, O, K, L, J, B, Y, U, T and End between them). Players can rebind
the game's controls, so make your keys settings at the top of the script. On Mac keyboards the
F-keys are brightness, Mission Control, volume and so on unless the player holds fn (or turns on
"Use F1, F2, etc. keys as standard function keys"); a letter key avoids that.

## Controller

Every menu made with `menu.lua` also works with a controller, with nothing to add to the script:

- RB + D-pad Right opens the Mods menu: one entry per script that has a menu, and Controller
  shortcuts, where each script's menu can get its own combo (a held LB or RB plus a D-pad
  direction). The choices are saved. The Mods menu's own combo can be changed there too.
- In a menu: D-pad up/down chooses (held: repeats), left/right changes a list, A selects, B goes
  back. B at the top of a menu opened from the Mods menu returns to it.
- The combos only count while no key or mouse button is held, because the keyboard also arrives
  as pad buttons in keyboard/mouse mode. RB + Back is the runtime's settings menu.
- The game still sees a combo's buttons for that one press (RB takes cover, D-pad Up is the
  phone), as with any controller shortcut.

`tools/scripts/tests/controller_test.lua` tests this with injected presses and the input script
`tools/scripts/tests/input_rb.txt` (`--input_script`).

## Examples

`tools/scripts/examples/` (in the release: `mods-examples/`, all off) has the complete example mods. To
install one, copy its folder into `scripts/`. `NOTES.md` says what was ported or changed, and
`X_test.lua` is an unattended test (`run_tests.sh X`).

| Mod | What it does | Keys | Based on |
|---|---|---|---|
| `fuel` | fuel per vehicle, gas stations, jerry can | F2 menu | [LeFix Simple Fuel](https://github.com/ikt32/gta5-simplefuel) (GPL-3.0) |
| `speedo` | speedometer HUD; shows `fuel`'s level when it runs | F3 menu | [LeFix Speedometer](https://github.com/ikt32/gta5-speedometer) (GPL-3.0) |
| `zombies` | zombie apocalypse: zombies, hordes, night runners | O menu | [GTAZ](https://github.com/McThizzin/GTAZ-ZombieMod) by Ruus Hardy (MIT, notice in the file) |
| `patrol` | Beat Patrol: police duty, calls, traffic stops, pursuits, arrests | F12 menu, Y accept/interact, U decline, T traffic stop, End | original |
| `trainer` | Mods Trainer: player, weapons (DLC included), vehicles, teleport, world | F4 menu | original |
| `pursuit` | Pursuit: tougher police, spike strips, roadblocks, surrender, chase HUD | K menu, hold L to surrender | original |
| `escort` | Escort: hire up to 7 armed bodyguards; follow, hold, attack orders | J menu, B attack the aimed-at ped | original |
| `chaos` | a random effect every 30 s (116 effects: peds, vehicles, player, world, screen) | I next effect | [Chaos Mod V](https://github.com/gta-chaos-mod/ChaosModV) (GPL-3.0; effect authors credited per effect) |
| `vehicle` | Vehicle Controls: indicators (auto-cancel), hazards, seatbelt, engine on/off, cruise control, doors, windows, lights, roof | 0 menu, Numpad 0-3, `.` and `+` | original |
| `powers` | Superpowers: flight, super jump without fall damage, super speed, force push, super punch | Numpad / menu, `*` fly, `-` push | original |
| `action` | Action Moves: bullet time with a meter, shoot-dodge slow motion, ragdoll on demand | = menu, `.` bullet time, `,` ragdoll | original |
| `persist` | Persistent Vehicles: saved cars stay where you parked them between sessions, with colours, plate and upgrades | ; menu, ' save / forget | original |
| `turf` | Turf Wars: nine gang zones on the map, three-wave wars to take them, income, counter-attacks | `\` menu, `/` start a war | original |
| `jobs` | Side Jobs: taxi, paramedic, towing, firefighter, deliveries, flight school and train driver; ranks, streaks, career page | `` ` `` menu | original |
| `firstperson` | First Person: a first-person view on foot and in vehicles (the 360 game has none) | `-` toggle, Shift + `-` menu | original |
| `photo` | Photo Mode: a free camera with freeze time, filters, field of view, roll, no HUD | Numpad Enter | original |
| `props` | Prop Placer: place ramps, barriers, containers and more; saved, they come back | Page Up menu, Page Down place | original |
| `races` | Street Races: race, time trial (ghost, medals) or knockout on city tracks, your own or random sprints; challenges, boost, splits, leaderboard, fees, bets, career | N menu, Left Shift boost, Shift + N checkpoint | original |
| `robbery` | Robberies: banks and planned heists (quiet or loud, crew, getaway car, vault dial), ATMs, mugging, witnesses, cash trucks, notoriety | M menu | original |
| `emotes` | Emotes: ambient actions, gestures, dances, walk styles, props in hand, emotes with someone, sit on seats, moods, favourites | X (on foot) menu, Shift + X repeat, Left Alt + 1-6 favourites | original |
| `survival` | Survival Needs: food, water, energy; stores, vending machines, food stands; river water and sickness; sleep and naps; difficulty | F9 menu | original |
| `dealer` | Car Dealer: showroom, test drives, finance, today's deal, tuning (paint, tint, plates, performance), insurance, a garage per character | F11 menu | original |
| `pet` | Pet Companion: a dog that follows, rides, fights, guards, fetches, sits and barks; bond, treats, vet | Right Ctrl menu, Right Ctrl while aiming | original |
| `world` | World Control: weather (or changing by itself), time (frozen, fast, real clock), traffic density, blackout, riots, wind, gravity, sea, scenes | F8 menu | original |

The C++ and C# originals read game memory and draw textures, which scripts here can't; the notes
list how each port replaces that. Every menu also works with the mouse, the controller (Mods menu:
RB + D-pad Right) and, on phones, by touch.

## Commands known to crash the Xbox 360 build

Some commands that are safe on PC crash this build, which takes the game down rather than raising
a Lua error. Avoid them, or use the safe alternative listed.

| Command | Seen | Use instead |
|---|---|---|
| `SET_VEHICLE_DAMAGE` (random offsets, damage 1000-10000) | guest read of 0xE4 straight away | `SET_VEHICLE_BODY_HEALTH`, `SET_VEHICLE_ENGINE_HEALTH`, `SMASH_VEHICLE_WINDOW`, `SET_VEHICLE_TYRE_BURST` |
| `SET_VEHICLE_TYRE_BURST` on a wheel the car doesn't have | guest read of 0 (`lr 0`) | a car's tires are 0, 1, 4, 5; 2 and 3 only on six-wheelers |
| `CREATE_VEHICLE` with the vehicle pool full | guest read of 0 (`lr 0`) | keep about 35 script and parked cars in a busy scene, with traffic turned down |

Commands with `Vector3*` out-parameters (`GET_CLOSEST_VEHICLE_NODE`, `GET_SAFE_COORD_FOR_PED`, ...)
write through the game's own vector copy-back, which the host performs after each call, so
`native.ref()` vectors hold the result. (Early versions of the host skipped it: those commands
returned true with 0,0,0.)

Passing a handle for an entity that no longer exists can also crash. Check `DOES_ENTITY_EXIST`
before calling commands on entities you didn't just create.
