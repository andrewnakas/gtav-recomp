**GTA V on Windows, Linux and Mac, plus iPhone and Android, from your own Xbox 360 copy: 0.6.2.**

0.6.2 is the first release since 0.5.0. It has everything from 0.6.0 (out briefly for Linux and
Android, then pulled) and 0.6.1 (a release candidate that never came out), and adds Lua mods.

| your device | download (below, under *Assets*) |
|---|---|
| Linux x64 (glibc 2.35 and GLIBCXX 3.4.32, e.g. Ubuntu 24.04) | `gtav-recomp-linux-x64.tar.gz` |
| Mac with Apple silicon (macOS 15+) | `gtav-recomp-macos-arm64.zip` |
| iPhone | built on your computer: *Build for iPhone* in the launcher (see 0.5.0's notes) |
| Android phone | `GTAV.apk` (also in the `android/` folder of the computer packages) |
| Windows 10/11 x64 | `gtav-recomp-windows-x64.zip` |

> **No game is included.** No Rockstar Games or Microsoft code, data or shaders are in these
> downloads. You bring your own Xbox 360 discs and title update, and everything made from them is
> made on your own computer or phone.

> [!WARNING]
> **What you build is for your devices only. Never share it.** Everything made from your discs is
> Rockstar Games' copyrighted work. The GPL covers only this project's code; follow the
> [rules for forks and downstream releases](https://github.com/andrewnakas/gtav-recomp#keeping-it-clean-rules-for-forks-and-downstream-releases).

---

## Install and update

New installs are the same as 0.5.0 (see its
[release notes](https://github.com/andrewnakas/gtav-recomp/releases/tag/v0.5.0)).

- **Windows and Linux, updating:** unpack 0.6.2 over your old folder. The first start notices the new version
  and builds the game code again from the game files already installed (a few minutes, no discs
  needed), then translates the game's shaders again (the first minutes of play are slower). Your
  saves stay.
- **Mac, updating:** replace GTAV.app with the new one. The first start builds the game code again
  from the installed game files (a few minutes, no discs needed).
- **Android:** install `GTAV.apk` over the old app and open it: it says the app was updated, press
  **Install**. The game files stay; the game is built again on the phone (about 10 minutes, keep it
  plugged in), then the shaders are translated again on the first start. That can take 10 minutes or more
  (*Preparing shaders* on the screen): the game is slow meanwhile and can show small gray squares.
  Restart the game once when it's done.
- **iPhone:** build the app again with the 0.6.2 launcher (*Build for iPhone*) and install it over
  the old one; the saves and settings in the app stay.

## New in 0.6.2

### Lua mods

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
- **For mod authors**: [docs/SCRIPTING.md](https://github.com/andrewnakas/gtav-recomp/blob/v0.6.2/docs/SCRIPTING.md):
  mod folders and `mod.ini` (name, version, requires), hot reload, built-in libraries (menus, world
  queries, ScriptHook V .NET-style helpers, game events, drawing), `storage`, sounds, controller and
  touch input, and editor autocomplete in `types/`.
- Mods cost nothing when none are installed: the host doesn't start.

### Fixes

- **Opening the pause menu no longer crashes the game at random (#22).** The menu renders a small
  picture into memory it gives back at once; the renderer's copy of it arrived a frame later and
  could overwrite whatever the game had put there since. Such late copies are now dropped.
- **Character portraits no longer turn up on road decals or hair** after the game reuses their
  memory (#137, #24, #89): written-back render targets are checked for CPU overwrites again.
- **The picture keeps its 16:9 shape** on MacBook, 16:10 and ultrawide screens, with black bars,
  instead of being stretched. "Keep 16:9 picture" in the settings menu (F1) turns that off.
- **Mouse look:** slow movements no longer disappear in the stick's deadzone, equal movements turn
  the camera equally sideways and up/down, and the speed no longer depends on the frame rate. The
  saved sensitivity goes back to 1 once, because values raised to get past the deadzone would be far
  too fast.
- **Mac: the sound follows the Mac's output device.** When headphones connected and took over at
  once (AirPods coming back, for example), the game often missed it and kept playing on the
  speakers while every other app played in the headphones, until it was restarted; if that device
  then went away, the sound stopped. The game now checks the output device every second and moves
  its sound within about 2 s. `--audio_follow_output=false` turns this off.
- **Mac: updating rebuilds the game code.** Opening a new version of the app over an installed game
  builds the game code again for it from the installed files, as on Linux (no discs, a few minutes).
- **Mac: the picture is set up again** when the screen changes size after a fullscreen switch.
  Before, every switch left the old picture surface behind, and the window could stay one solid
  colour.
- Mac and iPhone: the guard for cleared game objects (#3) reads the right address for objects in the
  top memory range.
- The game no longer crashes on the way out when it ends by itself.
- The Mac and iPhone apps show version 0.6.2 in Finder, in iOS Settings and in sideloading tools (they
  still said 0.5.0).

## Also new since 0.5.0 (from 0.6.1)

- **Android: shaders translate again (#92).** 0.6.0's shader translator couldn't start on phones,
  so every shader failed and the screen stayed black.
- **Android: no more flat gray squares on thin objects against the sky (#94):** poles, lamp posts
  and railings drawn as gray 16x16 tiles on Adreno. The lighting pass no longer skips tiles it
  took for empty sky (found and measured by @link2hearth: no GPU cost on an Adreno 840).
- **Android: Galaxy S22 / One UI link failure, "Pointer tag was truncated" (#48).** The build
  tools the app starts now run without Android's heap pointer tagging.
- **Android: phones with a CPU too old for this build** (Snapdragon 685 and other ARMv8.0 chips,
  #38, #104) now get a clear message on the setup screen instead of a crash during setup.
- **Android: all of the phone's fast CPU cores are used** on chips with fewer small cores (3+4+1
  and 2+5+1 layouts, e.g. Retroid Pocket, Snapdragon 8 Gen 3): ~20 -> 30 fps in the city on a
  Retroid Pocket G2 (#88, thanks @Koni2024).
- **Android, Adreno 8xx (Snapdragon 8 Elite and newer): surfaces out of the sun no longer render
  black** (#133, found by @ChristianKurz): those GPUs now resolve with compute shaders.
- **Android: possible fix for a crash at start on older Adreno drivers** (Retroid Pocket 5,
  Adreno 650 with Vulkan 1.1, #123): the renderer's placeholder textures use a more common
  format. Untested on that device.
- **Android: a crashed link is retried.** The game build on the phone sometimes stopped with
  *Linking failed*; the link now runs once more on one thread before giving up.
- **Phones: x1.75 and x2 anti-aliasing** in the settings menu for fast phones (#106, thanks
  @link2hearth).
- **Water: swimmers, jet skis and boats float on the drawn surface** instead of ~1 m under it
  (#105, found and fixed by @link2hearth).
- **Cars no longer run ~50% fast at ~60 fps (#12):** in vehicles the frame limiter now runs at 72
  fps, or 48 while the game can't hold 72, never near 60 where the handling speeds up. On by
  default (*30 fps in vehicles* in the menu; thanks @akash-mondal, #90).
- **No more freezes every few minutes late in a session** (#97, thanks @pm-rxtech): the buffer
  and texture caches released thousands of objects at once (up to half a second each time); now a
  few per frame. Cached textures are also retired earlier and in small batches (#102, thanks
  @LLltirlec).
- **Faster on slow CPUs: a 1 ms wait removed from every frame** (#135, thanks @pm-rxtech). The
  game waited on it once a frame; on a Mac's efficiency cores that was +27-49% fps and smoother
  play.
- **Low-end PC preset** in the settings menu (Esc), next to *Best image* and *Max performance*:
  960x540 (from the next start), 30 fps and a smaller texture cache, for 4-core laptops with
  8 GB (#98, #136).
- **Low-RAM PCs:** the renderer's texture memory can be lowered with
  `gtav_native_texture_budget_mb=384` in `gtav_settings.ini` (default 1024; #98).
- **Slow CPUs (fewer than 6 threads):** a warning was written to the log thousands of times a
  minute; now once (#98, #111).
- **Picture frozen while the game runs on (#111, maybe #67, #69):** when the graphics driver
  reported the window's swap chain as out of date with the window size unchanged, nothing was shown
  again. It is rebuilt now. Untested on the GPUs from those reports: please report.
- **Linux / Steam Deck: the game window no longer freezes with "not responding"** and no keyboard
  or controller input (#84): the game no longer draws to the runtime's hidden window.
- **Linux: updating over an older folder** rebuilds the game code by itself (above).
- **Radar stays zoomed in above 40 fps** after a cutscene or getting into a car (GPS line far too
  wide until a pause): fixed (#128, thanks @pm-rxtech).
- **Mac / Linux: releasing the mouse** (Control+Command / Ctrl+Super) no longer puts the player in
  stealth (#129, thanks @pm-rxtech).
- **DLC:** your own Xbox 360 DLC packages copied into `data/dlc` (single files or the console's
  whole `545408A7/00000002` folder) are installed at the next start (#108, thanks @pm-rxtech).
- **iPhone setup** measures free space the way iOS reports it (#117, thanks @samgoldsteinm).
- **Windows:** fixed mouse look (#93, #89), updating over an older folder
  without *Entry Point Not Found* (#96), the renderer's Vulkan errors in `logs\stderr.txt`, and the
  launcher on high-DPI screens (#40).

## Also new since 0.5.0 (from 0.6.0)

- **Sunlight and sun shadows (#62):** outdoors had only ambient light and nothing cast a shadow;
  falling rain was missing for the same reason. (#75, #80, thanks @akash-mondal and
  @sgt-sahil1967)
- **Blue band between the sea and the sky at the horizon (#26).** (#76, thanks @akash-mondal)
- **Mission Failed stuck above 30 fps:** the game timer keeps real time at any frame rate. (#85,
  thanks @pm-rxtech)
- **Map exploration lost after restarting the game (#52).** (#54, thanks @Magg27)
- **Garbled character portraits** in the pause menu and on the phone (#23, #24, #112). (#53,
  thanks @Magg27)
- **Android, Mali GPUs (#59):** the app no longer refuses them. Not tested on a Mali phone yet:
  please report.
- **iPhone / Android: FPS counter** inside the safe area and larger (#41).
- macOS: Control+Command releases the mouse (#86); wired Xbox One / Series pads (#87); the picture
  no longer pulses between two exposures. Phones: anti-aliasing setting (#78), fewer pipeline
  stutters on Apple (#77). Thanks @pm-rxtech and @akash-mondal.

## Known issues

- Steam Deck: occasional crashes in the prologue (#84). They stop in the same game memory as the
  pause menu crash fixed in this release, so 0.6.2 may help; not tested on a Deck yet.
- iPhone 18 Pro Max: a crash 1-2 minutes in on 0.5.0 (#125); not known yet whether 0.6.2 fixes it.
- Mac: the pause menu can stay on its loading screen (reported on 0.5.0; not seen in 123 openings of
  0.6.2 on an M1). If it happens to you, please attach the logs to an issue.
- Adreno 840 with the 07/30/26 driver: the GPU refuses to start (#110), a driver regression.
- Above 30 fps vehicles handle faster than on the Xbox (#12); *30 fps in vehicles* restores it.
- Android: a few small gray squares can stay on the ground after the shaders are first translated.
  Restarting the game clears them (seen on a Galaxy S23 FE).
- TV and video game sound too loud and not fading with distance (#50, #95).
- Example mods: Escort guards may not attack the person you point them at (they still follow you and
  hold a position). Vehicle Controls: cruise control can lose speed at very low frame rates.
- The open issues on GitHub list the rest. Logs are in `data/logs`; please attach them to an issue.

## Source and checks

- Built from branch `max-perf` at the tag `v0.6.2`. Linux in the Ubuntu 22.04 container (GLIBC
  2.35 / GLIBCXX 3.4.32). Windows cross-built on Linux with clang 19.1.5. Complete corresponding source: `gtav-recomp-src-v0.6.2.tar.xz` (this
  project, the ReXGlue SDK with every submodule, XenosRecomp and plume at the commits the binaries
  were built from; our changes are the `*.patch` files; the Mac app uses SDL 3.4.22 in place of
  the SDK's pinned SDL).
- Taint scans of the Windows, Linux and Mac packages and the unpacked APK: 0 failing.
- Windows 11 (RTX 4050 laptop), the released zip: updated over 0.5.0 without the discs (811 files
  match the reference build), 12 minutes in two unattended runs without a crash, then a play test
  (mouse look, sound, pause menu, fullscreen switch, Alt+Tab).
- Linux (RTX 4050 laptop, run on its Intel GPU): updated over 0.6.1 without the discs (the
  generated code matches the reference build, 811 files), new game to the prologue, the pause menu
  opened 97 times in 5 minutes without a crash.
- Mac (M1 MacBook Air): the pause menu fix (6 of 7 runs crashed without it, 0 of 13 with), an
  update from 0.5.0 without the discs, fullscreen switches, the 16:9 bars, mods. The released zip
  itself updated an older install without the discs, then ran a save for 15 minutes in two runs; the
  pause menu opened 123 times without a crash. iPhone 13 mini: the app built from the Mac package
  installs and starts.
- Android (Galaxy S23 FE, Adreno 730), the released APK: updated over 0.6.1 without the discs, the save
  loaded, the pause menu opened 20 times without a crash, two mods ran, and all shaders translated
  from nothing. 49 fps in the open world at first, about 30 once the phone was hot (44 C).
- Except for the runs of the released Windows and Mac zips and the APK, these checks were made with the release candidate,
  which differs from these files only in version stamps (compared file by file). Not tested: the iPhone app past its start, the Steam Deck, and on Windows a fresh install from the
  discs and the example mods.

| file | SHA-256 |
|---|---|
| `gtav-recomp-windows-x64.zip` | `9b31b0df7a66e9798ca92d2d0df82a20892717a116ab035b95961e3f87532f64` |
| `gtav-recomp-linux-x64.tar.gz` | `d198342d3aa8e3b0842caa7d1569955ce5bff13fc3dbaf3a259b26c664adeee8` |
| `gtav-recomp-macos-arm64.zip` | `27365b4f623469e6cae2da174cdd4324e1111a1264f0c110d5b7635b0b2f1874` |
| `GTAV.apk` | `669e94fd2f9a9a15b3bc22f5dc2d499e1fb0fa35455ae291bcbcfe62dd2ebabd` |
| `gtav-recomp-src-v0.6.2.tar.xz` | `2c176269d93e263087c54f0f4033878f79b0220888b62a049f321f6c724f6e86` |
