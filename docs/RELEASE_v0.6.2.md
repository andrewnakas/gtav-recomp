# v0.6.2 build sheet

Final build at the tag `v0.6.2` (`max-perf` 90ed840, 12-30), build id `v0.6.2` on every platform.
The tag first went on 70c9e87; the rebuild showed that the Mac and iPhone bundles still said
0.5.0, so 90ed840 sets both to 0.6.2 and the tag was moved there (no release had used it). The
game binaries are the 70c9e87 builds: 90ed840 changes only those two plists. 0.6.0-linux and
0.6.1 were only drafts, so 0.6.2 is the first public release after 0.5.0. Built here: Linux
package, APK, Mac zip, iPhone shell, source archive. The Windows zip was cross-built on Linux and
tested on Windows (below). Release notes: RELEASE_NOTES_v0.6.2.md. GitHub: `v0.6.2`, published
2026-12-31 18:51 UTC as Latest, with the four files below and the Windows zip (GitHub's digests match
these SHA-256s and the notes).

## What is in it, over v0.6.1

Lua mods (#107) and the fixes in RELEASE_NOTES_v0.6.2.md: portraits on decals (#137), the pause
menu crash (#22, 7d80372), Mac rebuild on update (885bd7e), the #3 guard address (c98d6b8), 16:9
picture, mouse look, Mac swap chain after a fullscreen switch, exit crash, Mac sound follows the
output device (2bdd812). APK version 0.6.2 / versionCode 8 (085e8bb).

## Files

| file | bytes | SHA-256 |
|---|---|---|
| `gtav-recomp-linux-x64.tar.gz` | 214,065,792 | `d198342d3aa8e3b0842caa7d1569955ce5bff13fc3dbaf3a259b26c664adeee8` |
| `gtav-recomp-macos-arm64.zip` | 196,852,141 | `27365b4f623469e6cae2da174cdd4324e1111a1264f0c110d5b7635b0b2f1874` |
| `GTAV.apk` | 181,605,797 | `669e94fd2f9a9a15b3bc22f5dc2d499e1fb0fa35455ae291bcbcfe62dd2ebabd` |
| `gtav-recomp-src-v0.6.2.tar.xz` | 134,798,984 | `2c176269d93e263087c54f0f4033878f79b0220888b62a049f321f6c724f6e86` |
| `ios-shell-v0.6.2.tar` (not uploaded) | 29,009,408 | `d7dca1b93fef35cd92763967ae2d66e0705973c54424080ec25c9d1f95b399fa` |

- **Linux**: 913 files, 626 MB unpacked. Compat container (`tools/release/compat/build.sh`,
  JOBS=6; incremental over RC1, so it took 38 s), packaged again at 90ed840 into
  `dist/v0.6.2-final` with `--compat --llvm build/llvm-19.1.5-rel --licenses dist/v0.5.0/licenses
  --ios dist/v0.6.2-final/ios --android dist/v0.6.2/android --expected tools/release/expected.txt
  --tar`. Floors GLIBC 2.35 / GLIBCXX 3.4.32 (checked with `objdump -T` on the 11 ELF files).
- **APK**: versionCode 8 / 0.6.2, 13 libs, signer certificate SHA-256 `3b070344...b33231b1` (the
  same key as 0.5.0 and 0.6.1, so it installs over them). `build_sdk.sh all`, `build/android-dll`
  reconfigured, `make_shell.sh dist/v0.6.2/android`.
- **Mac**: 1,432 files, 571 MB unpacked, `codesign --verify --deep --strict` OK; holds `android/`
  (the APK above) and `ios/` (the shell below). The Mac and iPhone shells were reconfigured and
  rebuilt (`bug_report.cpp` only); the SDKs are the 2bdd812 builds (nothing in them changed since).
  At 90ed840 the launcher and the shell app were built again for the plists; without their
  signatures `GTAV` and the iPhone `gtav` are byte-identical to the 70c9e87 ones.
  The Mac uses SDL 3.4.22 (4efb4a0), the other platforms the SDK's pinned SDL (8bf3b72).
- **iPhone shell**: `build/release-mac/ios-shell-app` as `ios/`, 481 files: the `ios/` folder for
  the Windows package. Not a release asset (0.6.1 had none either).
- **Source**: `sh tools/release/make_source_archive.sh
  dist/v0.6.2-final/gtav-recomp-src-v0.6.2.tar.xz v0.6.2 rexglue-sdk thirdparty/XenosRecomp
  thirdparty/plume` on the 4050 (the script is not marked executable): 23,057 files (794 MB
  unpacked), this repo at 90ed840, SDK f5337cd, XenosRecomp 990d03b, plume 0ce184b, every
  submodule at its commit. RC1 had no source archive.

## The 4050's traps (still true)

- `~/android-tools` (JDK, SDK with NDK r29, build-tools 36, **the APK signing key**) is only in the
  Toshiba archive `linux-offload/1223/android-tools.tar`: unpack it to `~` for an APK build, delete
  it after (3.2 GB). Without it `build_apk.sh` makes a NEW key, and that APK won't install over
  0.6.1.
- `dist/` is on the Toshiba (`4050-offload-2026-12-29/gtav-linux/dist.tar`); only
  `dist/v0.5.0/licenses` was taken back out.
- `rexglue-sdk/` on the 4050 had missed the 12-23 mouse-look files until RC1; it now equals the
  patch exactly, as do XenosRecomp and plume.

## Checks

- **Taint scans** (on the 4050, game files on the Toshiba `gtav-rex/game`, reference codegen from
  `linux-offload/1223/gtav-e2e-linux-cg.tar`, the 0.6.1 install's `spirv` and `shader_cache` as
  sources), all **PASS, 0 failing**: the Linux package (913 files), the unpacked APK with kit.zip
  (741 files), and the Mac package (1,432 files, `scan_release_macos.sh` with `basefile.bin`, and
  `basefile_tu27.bin` plus the Mac's own `spirv` and `shader_cache` as sources). Short runs only,
  in the same files and of the same lengths as RC1 (longest: rexglue / librexglue_exe 112 B).
  Run one at a time (`~/gtav-logs/scanG_all.sh`, `scanG_macwait.sh`): with other sessions
  loading the 4050, two scans at once, and later the Mac scan alone, hit the 8 GB floor; the
  last run waited for 16 GB free.
- **Release vs RC1, file by file** (RC1 below): the same 913 Linux and 1,432 Mac files. Linux: 5
  differ, all version stamps: `gtav_fast` and the iPhone `gtav` (build id), the APK (its
  `libgtav_fast.so`), `librexruntime.so` (the SDK's `REXGLUE_BUILD_TIMESTAMP`, written at every
  configure) and the iPhone `Info.plist` (0.6.2 and the bundle build time). Mac: 9 differ,
  `gtav_fast`, the iPhone `gtav` and `Info.plist`, the APK, the launcher's `Info.plist` (0.6.2),
  `gtav_release.txt` (names the version) and the signatures that follow (both `CodeResources`,
  the launcher's embedded signature); `librexruntime.dylib` is unchanged (the Mac SDK was not
  configured again). So the RC1 runs below stand for this build.
- **Linux update over 0.6.1** (RC1; Toshiba `gtav-install-0610`, the tarball unpacked over it,
  `./gtav_launcher --cli`, `GTAV_JOBS=4`): "new version" rebuild without discs, generated code
  matches the reference build (811 files), 407 files compiled, game code rebuilt (~17 min: codegen
  took ~14 min at nice 10 on the busy 4050). Over ssh the game needs `SDL_VIDEO_DRIVER=offscreen`
  ("No available video device" otherwise).
- **Linux boot** (RC1), on the Intel UHD iGPU (`VK_ICD_FILENAMES=.../intel_icd.json`; the RTX 4050
  was busy with training), hidden, muted, A every 3 s for 4 min, then Start at random 0.5-2.6 s
  gaps for 5 min: prologue bank in under 90 s (~1,000 draws, lit, HUD and minimap right); the
  pause menu opened 97 times and drew every time (map tab, Michael's face in the corner, not stuck
  loading); ran the full 15 min (ended by the timeout); no guest errors; one late copy dropped
  (0x4000 bytes, the pause picture, as designed).
- **iPhone (13 mini)**, RC1: `GTAV --iphone` from the Mac package (codegen matches, 811 files; 406
  compiled; 3,617 shaders, 0 failed), `GTAV.ipa` 155 MB installed over the 11-27 build with
  `tools/ios/install_ipa_dev.sh` (Documents kept; saves, settings and logs backed up first to
  `~/gtav05/phone-backup-2026-12-30`), launched muted: shader storage and the 28 MB pipeline cache
  loaded, the audio session failed once and the silent thread's retry opened it 2.4 s later. The
  phone locked after ~1 minute and iOS ended the suspended app (no crash or Jetsam report), before
  the first frame. **The phone still needs a run with the screen kept on.** The release build
  (from the 90ed840 Mac package: codegen matches, 406 compiled, 3,617 shaders, 0 failed; ipa
  162 MB) is installed over it (backups `phone-backup-2026-12-30b`/`c`, saves kept); the phone
  lists GTA V 0.6.2. Not launched (phone locked).
- **Mac** (M1 MacBook Air, 12-23, before RC1): the pause menu fix (6 of 7 runs crashed without it,
  0 of 13 with), an update from 0.5.0 rebuilt by the 0.6.2 launcher, fullscreen switches, 16:9
  bars, mods.

## Mac: the released zip (2026-12-31, M1 Air, game files on the TRANSFER stick)

- `27365b4f...` unzipped with ditto: signature OK, version 0.6.2. `GTAV --rebuild` over the t15 install
  (built 12-23 by an earlier 0.6.2 build), no discs: 811 of 811 match, 406 files compiled in 447 s with 2 jobs, linked.
- Started by its launcher (`--home`, hidden, muted), save loaded into Los Santos, no mods:
  - 480 s, Start pressed at random 0.5-2.6 s gaps: 107 openings, each closed again, no crash, one
    late copy dropped by the #22 guard; 30,445 guest frames.
  - 400 s, menu held open 12 s at a time: 16 openings (the last one still open at the stop), every
    picture shows the finished menu or its fade-in, 8 late copies dropped.
- The "pause menu stuck loading" report (0.5.0) was not reproduced.

## Windows package (cross-built on Linux, tested on Windows 2026-12-31)

`gtav-recomp-windows-x64.zip`, 157,779,432 bytes, SHA-256
`9b31b0df7a66e9798ca92d2d0df82a20892717a116ab035b95961e3f87532f64`, from the unmodified tag, built on
Linux with clang 19.1.5 and the MSVC 14.44 / SDK 10.0.26100 headers (details: `BUILD_INFO.txt` in
the Toshiba's `gtav-0.6.2-windows`). Taint scan PASS (the launcher's 136-byte run is the UCRT's
lower/upper case tables, also in libucrt.lib and in 0.5.0's launcher). Uploaded to the draft;
GitHub's digest matches.

On the 4050 in Windows 11, unpacked over the 0.5.0 install (`E:\gtav-install-0500-win`):
- The launcher saw the new version by itself, no discs: codegen 763 s and exited cleanly (the Wine
  exit hang does not happen on Windows), 811 of 811 match, 407 files compiled in 330 s (12 jobs),
  `gtav_game.dll` linked.
- Hidden, muted boot with the launcher's arguments, A tapped every 2 s: the first 5 minutes are
  the shader translation on the loading screen; the second run was in the world after 80 s, ~1,050
  draws a frame at ~123 fps, 12 minutes over both runs, no crash. Log: only the known
  `gta5_cache_x.dat` line.
- Owner play test: pass (mouse look, sound, pause menu, F1 fullscreen switch, Alt+Tab, quit).
- Not checked: the mods, cruise control and escort (left for the Linux check), a fresh install
  from the discs on Windows.

## Not tested here

The iPhone past boot, Android on a phone (only a Quest 3 is on the 4050), Steam Deck.

## RC1 (superseded)

RC1 was built at 085e8bb (Linux, Android) and 2bdd812 (Mac, iPhone), untagged, so its build ids
read `v0.6.1-51-g085e8bb` and `v0.6.0-linux-95-g2bdd812`: Linux tar 214,065,661 B `317afe9b...`,
APK 181,605,797 B `11679b03...`, Mac zip 196,852,008 B `576f47aa...`, iPhone shell tar
`0fe3f4e1...`. Its Mac outputs are on nakas-1080 (`~/mac-offload/2026-12-30/gtav-v062-rc1`), its
Linux files in the 4050's `dist/v0.6.2-rc1`.
