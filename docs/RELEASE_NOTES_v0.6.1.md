**GTA V on Windows, Linux and Mac, plus iPhone and Android, from your own Xbox 360 copy: 0.6.1.**

0.6.1 replaces 0.6.0. That release came out for Linux and Android, and was pulled because its
Android app couldn't translate shaders: the screen stayed black. 0.6.1 has everything 0.6.0 had,
fixes that, and comes for every platform.

| your device | download (below, under *Assets*) |
|---|---|
| Windows 10/11 x64 | `gtav-recomp-windows-x64.zip` |
| Linux x64 (glibc 2.35 and GLIBCXX 3.4.32, e.g. Ubuntu 24.04) | `gtav-recomp-linux-x64.tar.gz` |
| Mac with Apple silicon (macOS 15+) | `gtav-recomp-macos-arm64.zip` |
| iPhone | built on your computer: *Build for iPhone* in the launcher (see 0.5.0's notes) |
| Android phone | `GTAV.apk` (also in the `android/` folder of every computer package) |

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

- **Windows / Linux, updating:** unzip or unpack 0.6.1 over your old folder. The first start
  notices the new version and builds the game code again from the game files already installed
  (a few minutes, no discs needed), then translates the game's shaders again (the first minutes
  of play are slower). Your saves stay. (Updating that way to 0.5.0 failed with *Entry Point Not
  Found*, #96; 0.6.1 handles it.)
- **Mac:** replace GTAV.app with the new one.
- **Android:** install `GTAV.apk` over the old app and open it: it says the app was updated, press
  **Install**. The game files stay; the game is built again on the phone (about 10 minutes, keep
  it plugged in), then the shaders are translated again on the first start.

## New in 0.6.1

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
- **Phones: x1.75 and x2 anti-aliasing** in the settings menu for fast phones (#106, thanks
  @link2hearth).
- **Water: swimmers, jet skis and boats float on the drawn surface** instead of ~1 m under it
  (#105, found and fixed by @link2hearth).
- **Windows: mouse look works (#93, #89).** Mouse buttons worked but moving the mouse did not
  turn the camera.
- **Windows / Linux: updating over an older folder** rebuilds the game code by itself (#96, above).
- **Picture frozen while the game runs on (#111, maybe #67, #69):** when the graphics driver
  reported the window's swap chain as out of date with the window size unchanged (Intel UHD 620 on
  Windows), nothing was shown again. It is rebuilt now. Untested on those GPUs: please report.
  On Windows the renderer's Vulkan errors now go to `logs\stderr.txt` next to `gtav_fast.exe`.
- **Android: possible fix for a crash at start on older Adreno drivers** (Retroid Pocket 5,
  Adreno 650 with Vulkan 1.1, #123): the renderer's placeholder textures use a more common
  format. Untested on that device.
- **Android: a crashed link is retried.** The game build on the phone sometimes stopped with
  *Linking failed*; the link now runs once more on one thread before giving up.
- **Low-RAM PCs:** the renderer's texture memory can be lowered with
  `gtav_native_texture_budget_mb=384` in `gtav_settings.ini` (default 1024; #98).
- **Slow CPUs (fewer than 6 threads):** a warning was written to the log thousands of times a
  minute; now once (#98, #111).
- **Linux / Steam Deck: the game window no longer freezes with "not responding"** and no keyboard
  or controller input (#84): the game no longer draws to the runtime's hidden window.
- **Faster on slow CPUs: a 1 ms wait removed from every frame** (#135, thanks @pm-rxtech). The
  game waited on it once a frame; on a Mac's efficiency cores that was +27-49% fps and smoother
  play.
- **Low-end PC preset** in the settings menu (Esc), next to *Best image* and *Max performance*:
  960x540 (from the next start), 30 fps and a smaller texture cache, for 4-core laptops with
  8 GB (#98, #136).
- **Cars no longer run ~50% fast at ~60 fps (#12):** in vehicles the frame limiter now runs at 72
  fps, or 48 while the game can't hold 72, never near 60 where the handling speeds up. On by
  default (*30 fps in vehicles* in the menu; thanks @akash-mondal, #90).
- **Android, Adreno 8xx (Snapdragon 8 Elite and newer): surfaces out of the sun no longer render
  black** (#133, found by @ChristianKurz): those GPUs now resolve with compute shaders.
- **No more freezes every few minutes late in a session** (#97, thanks @pm-rxtech): the buffer
  and texture caches released thousands of objects at once (up to half a second each time); now a
  few per frame. Cached textures are also retired earlier and in small batches (#102, thanks
  @LLltirlec).
- **Radar stays zoomed in above 40 fps** after a cutscene or getting into a car (GPS line far too
  wide until a pause): fixed (#128, thanks @pm-rxtech).
- **Mac / Linux: releasing the mouse** (Control+Command / Ctrl+Super) no longer puts the player in
  stealth (#129, thanks @pm-rxtech).
- **DLC:** your own Xbox 360 DLC packages copied into `data/dlc` (single files or the console's
  whole `545408A7/00000002` folder) are installed at the next start (#108, thanks @pm-rxtech).
- **iPhone setup** measures free space the way iOS reports it (#117, thanks @samgoldsteinm).

## From 0.6.0 (now on every platform)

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
- **Windows launcher on high-DPI screens (#40).**
- macOS: Control+Command releases the mouse (#86); wired Xbox One / Series pads (#87); the picture
  no longer pulses between two exposures. Phones: anti-aliasing setting (#78), fewer pipeline
  stutters on Apple (#77). Thanks @pm-rxtech and @akash-mondal.

## Known issues

- Intel UHD 620 laptops: the picture could stay on the Ludendorff text while the game ran (#111).
  0.6.1 has a likely fix (above); if it still happens, please attach `data\logs\gtav.log` and
  `logs\stderr.txt` there.
- Steam Deck: occasional crashes in the prologue (#84).
- Adreno 840 with the 07/30/26 driver: the GPU refuses to start (#110), a driver regression.
- Above 30 fps vehicles handle faster than on the Xbox (#12); *30 fps in vehicles* restores it.
- TV and video game sound too loud and not fading with distance (#50, #95).
- The open issues on GitHub list the rest. Logs are in `data/logs`; please attach them to an issue.

## Source and checks

- Built from branch `max-perf` at the tag `v0.6.1`. Linux in the Ubuntu 22.04 container (GLIBC 2.35
  / GLIBCXX 3.4.32). Complete corresponding source: `gtav-recomp-src-v0.6.1.tar.xz` (this project,
  the ReXGlue SDK with every submodule, XenosRecomp and plume at the commits the binaries were built
  from; our changes are the `*.patch` files).
- Checked on Linux (RTX 4050): fresh install from the discs, updates over 0.6.0 (the game code
  rebuilt without the discs), new game to the prologue, taint scans of the package and the APK
  (0 failing). On a Galaxy S23 FE: 0.6.1 installed over 0.5.0, the game rebuilt on the phone,
  played on an existing save, the gray tiles gone.

| file | SHA-256 |
|---|---|
| `gtav-recomp-linux-x64.tar.gz` | `96a073a102ebf9636763307e1a430d09d8f52f55cee8dd0af0fe2e3d73cfc077` |
| `GTAV.apk` | `ca8fdcb8900415bbc1beb104175d6f71e025b8aa3e0e4c815d9450e4e1fb4af5` |
| `gtav-recomp-src-v0.6.1.tar.xz` | `a4600bbf70605e203b58cdb0e77f554f3580614966d04b1aa89e5353afbddc04` |
