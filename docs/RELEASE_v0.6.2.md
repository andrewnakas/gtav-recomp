# v0.6.2 build sheet (release candidate 1)

RC1 at `max-perf` 085e8bb (12-30), untagged. 0.6.0-linux and 0.6.1 were only drafts, so 0.6.2 is the
first public release after 0.5.0. Built here: Linux package, APK, Mac zip, iPhone shell. The
Windows zip is not built (owner: not this round).

**Build ids are not final.** They come from `git describe` at configure time, and there is no
`v0.6.2` tag yet: Linux and Android say `v0.6.1-51-g085e8bb` (the 4050 has a local `v0.6.1` tag
that was never pushed), Mac and iPhone say `v0.6.0-linux-95-g2bdd812` (built one commit earlier; the
only later change is the APK version). For the release: tag `v0.6.2` (owner), reconfigure and
rebuild everything, repackage, scan again.

## What is in it, over v0.6.1

Lua mods (#107) and the fixes in RELEASE_NOTES_v0.6.2.md: portraits on decals (#137), the pause
menu crash (#22, 7d80372), Mac rebuild on update (885bd7e), the #3 guard address (c98d6b8), 16:9
picture, mouse look, Mac swap chain after a fullscreen switch, exit crash, Mac sound follows the
output device (2bdd812). APK version 0.6.2 / versionCode 8 (085e8bb).

## Linux package

`gtav-recomp-linux-x64.tar.gz` 214,065,661 bytes, SHA-256
`317afe9b164874a6c0a53761141fe88076d905dabe457562807b0250091f5025`; 913 files, 626 MB unpacked.
Compat container (`tools/release/compat/build.sh`, JOBS=6), packaged with `--compat --llvm
build/llvm-19.1.5-rel --licenses dist/v0.5.0/licenses --ios dist/v0.6.2-rc1/ios --android
dist/v0.6.2-rc1/android --expected tools/release/expected.txt --tar`. Floors GLIBC 2.35 /
GLIBCXX 3.4.32. `ios/` is the 0.6.2 iPhone shell from the Mac (byte-identical, 481 files).

Before building, on the 4050: `rexglue-sdk/out` was gone (disk cleanup), so the SDK was built from
scratch in the container; `rexglue-sdk/` itself lacked the 12-23 mouse-look files (it was never
updated from the patch), so 8 SDK files were brought up to the patch; afterwards the SDK,
XenosRecomp, plume and SDL trees all equal their patches exactly (SDL submodule line aside).
`dist/` is on the Toshiba (`4050-offload-2026-12-29/gtav-linux/dist.tar`); only
`dist/v0.5.0/licenses` was taken back out.

## APK

`GTAV.apk` 181,605,797 bytes, SHA-256
`11679b03132613bdb6e62e5871008a8c073c285956d7d21f539fc2682de926cb`, versionCode 8 / 0.6.2, signer
certificate SHA-256 `3b070344...b33231b1` (the same key as 0.5.0 and 0.6.1, so it installs over
them). `build_sdk.sh` (android-arm64 from scratch), `build/android-dll` (reconfigured for the build
id), `make_shell.sh dist/v0.6.2-rc1/android`; the phone clang, lld, dxc and XenosRecomp are the
12-05 builds (XenosRecomp's patch has not changed since 12-04).

`~/android-tools` (JDK, SDK with NDK r29, build-tools 36, the signing key) had been archived to the
Toshiba on 12-23 (`linux-offload/1223/android-tools.tar`) and deleted. It was unpacked for this build
and deleted again; the archive is still there. Without it `build_apk.sh` would make a NEW key, and
that APK would not install over 0.6.1.

## Mac zip

`gtav-recomp-macos-arm64.zip` 196,852,008 bytes, SHA-256
`576f47aa77f1566e0b0b448f262a48987b5326f5ecb1e2af19521eb62aac634d`; 1,432 files, 571 MB unpacked;
`codesign --verify --deep --strict` OK. Holds `android/` (the APK above) and `ios/` (the shell
below).

## iPhone shell

`ios-shell-v0.6.2-rc1.tar` 29,009,408 bytes, SHA-256
`0fe3f4e167d261d3bce7e4b7fd18b6b45ca8434c5da3f1418a82232fd85d0b82` (= `build/release-mac/ios-shell-app`
as `ios/`, 481 files): the `ios/` folder for the Linux and Windows packages.

## Checks

- **Taint scans PASS, 0 failing** (on the 4050, game files on the Toshiba `gtav-rex/game`,
  reference codegen from `linux-offload/1223/gtav-e2e-linux-cg.tar`, the 0.6.1 install's `spirv`
  and `shader_cache` as sources): Linux package (913 files), unpacked APK with kit.zip (741 files),
  and the Mac package (1,432 files, `scan_release_macos.sh` with `basefile.bin`, and
  `basefile_tu27.bin` plus the Mac's own `spirv` and `shader_cache` as sources). Short runs only, as
  0.6.1: rexglue 112 B, librexruntime 72 B, gtav_fast / libgtav_fast 32 B, clang++ and
  libgtav_setup 24 B, gprlr_inline.h 16 B, and new `types/natives.d.lua` 16 B.
- **iPhone (13 mini)**: `GTAV --iphone` from the Mac package (codegen matches, 811 files; 406
  compiled; 3,617 shaders, 0 failed), `GTAV.ipa` 155 MB installed over the 11-27 build with
  `tools/ios/install_ipa_dev.sh` (Documents kept; saves, settings and logs backed up first to
  `~/gtav05/phone-backup-2026-12-30`), launched muted: shader storage and the 28 MB pipeline cache
  loaded, the audio session failed once and the silent thread's retry opened it 2.4 s later.
  The phone locked after ~1 minute and iOS ended the suspended app (no crash or Jetsam report),
  before the first frame. **The phone needs a run with the screen kept on.**
- **Linux update over 0.6.1** (Toshiba `gtav-install-0610`, the final tarball unpacked over it,
  `./gtav_launcher --cli`, `GTAV_JOBS=4`): "new version" rebuild without discs, generated code
  matches the reference build (811 files), 407 files compiled, game code rebuilt (~17 min: codegen
  took ~14 min at nice 10 on the busy 4050). Over ssh the game needs `SDL_VIDEO_DRIVER=offscreen`
  ("No available video device" otherwise).
- **Linux boot**, on the Intel UHD iGPU (`VK_ICD_FILENAMES=.../intel_icd.json`; the RTX 4050 was
  busy with training), hidden, muted, A every 3 s for 4 min, then Start at random 0.5-2.6 s gaps
  for 5 min: prologue bank in under 90 s (~1,000 draws, lit, HUD and minimap right); the pause
  menu opened 97 times and drew every time (map tab, Michael's face in the corner, not stuck
  loading); ran the full 15 min (ended by the timeout); no guest errors; one late copy dropped
  (0x4000 bytes, the pause picture, as designed).

## Not tested here

Windows (not built), a Mac boot from the zip (no game files on the Mac: TRANSFER stick), the
iPhone past boot, Android on a phone (only a Quest 3 is on the 4050), Steam Deck.
