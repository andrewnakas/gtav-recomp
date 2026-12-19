# v0.6.1 build sheet (release candidate)

Replaces v0.6.0-linux (drafted again: its APK could not translate shaders). Code at tag `v0.6.1` (re-cut 12-14, see the draft's target)
on `max-perf` (Android 0.6.1, versionCode 7). Built here: Linux package, APK, source archive.
To build on the owner's machines: Windows zip, Mac zip / iPhone shell (shared fixes are in the
same tag; the Windows launcher cross-compiles with clang-cl, ~/winsdk).

## What is in it, over v0.6.0

| fix | commit | tested |
|---|---|---|
| Launcher rebuilds the game code when a new version is unpacked over an old one (#96) | 3a09904 | Linux: two updates over older installs (auto rebuild 194-203 s, game runs); Windows cross-compiled only |
| Windows mouse look: raw mouse input claimed back from SDL's thread (#93, #89) | 1273e92 | syntax-checked against the Windows SDK; **not run on Windows** |
| Ocean offset 32_32_FLOAT writeback (#105, @link2hearth) | b5d79d8 | reporter on Windows + Android; here: game runs, no beach scene |
| Phone menu x1.75 / x2 (#106) | de2990b | compiled (Android) |
| Linux launcher `--window_presenter=false` (#84, #118) | 6ef72f0 | Linux: launcher start, renders; **not run on a Deck** |
| Android XenosRecomp static + NEEDED check (#92) | 6249bca | APK's translator needs only libdxcompiler/libc/libm/libdl; S23 FE: 0 shader failures |
| Android heap tagging off in the build tools (#48) | 79f2557 | S23 FE on-phone build OK (not an S22) |
| Android CPU check (#38, #104) | 3f927f0 | S23 FE passes; no ARMv8.0 phone here |
| Android little cores from clocks (#88) | ee575a3 | already on origin/max-perf |
| Swap chain rebuilt when acquire/present fails; Windows stderr.txt (#111) | 6d75488 | Linux: acquire failed ~11x in 5 min with a hidden window, rebuilt, renders; **not run on Intel UHD / Windows** |
| Null textures RGBA8 (#123) | 400bffb | Linux renders; S23 FE (final APK); **not on an Adreno 650** |
| SDK: too-few-cores warning once (#98, #111) | eb6587d | compiled; branch not reachable on this 20-thread laptop |
| Texture budget in gtav_settings.ini, desktop (#98) | f6537dc | Linux: ini value 384 -> budget 384 MB |
| Android tile variant `_tiles3`, no sky tiles (#94, @link2hearth); 6ef91c7 undone (it changed nothing: Android also needs GTAV_NATIVE_FETCH_RESOLVE=1); phone link retried on one thread | 33a4a1f | S23 FE: `_tiles3` made and used, sky normal, 41 fps; link retry not triggered in 3 builds since |
| PRs merged 12-14: #135 XMPGetStatus sleep, #129 mouse release / stealth, #128 radar zoom, #97 + #102 cache retirement, #108 DLC install (+ UTF-8 file names), #117 iPhone free space, #103 macOS CI workflow, #90 vehicles 72/48 fps (#12) | max-perf merges | Linux: game reaches the world, renders, caches ~330 MB after 4 min; #108/#117/#129/#128 as tested by their authors (macOS); #117 iPhone shell **not compiled here** |
| Android Adreno 8xx: compute colour resolves (#133) | 646beed | S23 FE (Adreno 740, not affected): off 48.3 / on 44.6 fps, picture right both ways, so 8xx only; **no Adreno 8xx here** |
| Low-end PC preset (#98, #136) | 5696786 | compiled; the button was not clicked here (no input path in the headless test) |

## Linux package

`gtav-recomp-linux-x64.tar.gz` 212,962,396 bytes, SHA-256
`96a073a102ebf9636763307e1a430d09d8f52f55cee8dd0af0fe2e3d73cfc077`; 811 files, 623 MB unpacked.
Compat container (`tools/release/compat/build.sh`, build id `v0.6.1`), packaged with
`--compat --llvm build/llvm-19.1.5-rel --licenses dist/v0.5.0/licenses --ios dist/v0.5.0/ios
--android dist/v0.6.1-rc3/android --tar`. `ios/` is still the 0.5.0 iPhone shell (the Mac builds the
0.6.1 one).

## APK

`GTAV.apk` 180,835,749 bytes, SHA-256
`ca8fdcb8900415bbc1beb104175d6f71e025b8aa3e0e4c815d9450e4e1fb4af5`, versionCode 7 / 0.6.1
(`build/android-dll` at the tag, `make_shell.sh`).

## Source

`gtav-recomp-src-v0.6.1.tar.xz` 134,331,892 bytes, SHA-256
`a4600bbf70605e203b58cdb0e77f554f3580614966d04b1aa89e5353afbddc04`
(`make_source_archive.sh ... v0.6.1 rexglue-sdk thirdparty/XenosRecomp thirdparty/plume`).

## Checks

- **Fresh install from the discs** (Toshiba `gtav-install-0610`, `--cli --setup`, `GTAV_JOBS=4`):
  files checked, generated code matches the reference build (811 files), 407 files in 247 s,
  `data/game_built.txt` written. New game through the launcher (hidden, muted, A every 3 s):
  prologue bank, 3,667 shaders translated from an empty `data/spirv`, 3 frames with missing
  draws at the start.
- **Update over 0.6.0** (Toshiba `gtav-install-0600`, 0.6.1 test package unpacked over it): "new
  version" rebuild without discs (203 s), game runs, bank renders. **Update with the final
  tarball** over the 0.6.1 test install: rebuild 194 s, game reaches the bank (1,021 draws).
- **Phone (Galaxy S23 FE, Android 16):** 0.6.1 installed over 0.5.0 with `adb install -r`, 15 GB
  of game data kept; the app says it was updated, Install rebuilt the game on the phone (codegen
  matches, 406 files), the game started on the save; 0.5.0's shaders replaced by the stamp,
  translated again in ~7.5 min; gray tiles test above; portraits on the phone (incoming call)
  show the face; 38-43 fps in the city.
- **Taint scans** (`scan_release.sh`, the installs' `data/spirv` and `shader_cache` as sources):
  package and unpacked APK (741 files with kit.zip): **PASS, 0 failing**, the same short runs as
  0.6.0 (rexglue 112 B, librexruntime 72 B, gtav_fast / libgtav_fast 32 B, clang++ 24 B,
  gprlr_inline.h 16 B).
- **Rebuilt at eb6587d** (swap chain rebuild, RGBA8 null textures, core warning once): phone
  game rebuilt again (first link attempt crashed in lld with no message, the retry linked; one
  earlier intermittent lld crash on this phone in November), beach at 48 fps, 0 shader failures,
  no gray tiles; Linux runs with the fixes (above); final package and APK taint scans PASS, 0
  failing; package needs GLIBC 2.35 at most. (A host SDK build had overwritten the shared
  `rexglue-sdk/out/linux-amd64/Release` outputs; the compat build was redone from clean outputs.)
- **Re-cut at 33a4a1f (12-12):** build ids exactly `v0.6.1` (docs stashed while configuring);
  final APK installed over the previous build on the S23 FE, game rebuilt and linked first try,
  0 shader failures; Linux update over the previous RC: rebuilt in 175 s, bank renders; scans of
  the package and the APK PASS, 0 failing; GLIBC 2.35 at most.
- **Re-cut 12-14 (merged PRs, #133, Low-end PC preset):** build ids exactly `v0.6.1`; an APK of the same
  code (before the notes commit) installed over the previous RC on the S23 FE, game rebuilt on the phone (codegen matches,
  541 s), city at 46 fps; package and APK scans PASS, 0 failing; final tarball unpacked over the previous RC
  (Toshiba `gtav-install-0610`): new-version rebuild without discs (433 s at 3 jobs), game reaches
  the bank (1,021 draws).
- **Performance:** no change on desktop hot paths (the mouse claim runs every 50 ms on Windows
  only; the writeback adds one format case). Phones run in-pass resolves again, as 0.5.0 did.

## Not tested here

Windows (mouse look, launcher update, the package itself), Mac, iPhone, Steam Deck, Mali, an
S22 (#48), an ARMv8.0 phone (#38).
