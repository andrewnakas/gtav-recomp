#!/bin/sh
# run_tests.sh RUNTIME_DIR INSTALL_DIR [test ...]: runs each Lua test alone in the game (headless,
# muted, a save loaded by pressing A), with the mod it tests, and prints its PASS/FAIL lines.
#
#   RUNTIME_DIR  folder with gtav_fast (or gtav) and its libraries
#   INSTALL_DIR  an installed game: INSTALL_DIR/data/{game,user,update} (data/user with a save)
#   test         an example (trainer, fuel, speedo, zombies, patrol, pursuit, escort, chaos),
#                sandbox, libs or controller; default: all of them
#
# Env: OUT (logs and the scripts folders; default ./script-tests), LIBS_FROM_DISK=1 (use
# tools/scripts/lib, not the game's built-in copies), SPIRV_DIR (default
# RUNTIME_DIR/spirv), SECS (most seconds per test, 600), A_SECS (A pressed every 2 s for this long to
# load the save, 150), EXTRA (more game flags). A test ends early when it logs "test done".
set -u
rt=$(cd "$1" && pwd) inst=$(cd "$2" && pwd); shift 2
here=$(cd "$(dirname "$0")" && pwd)
OUT=${OUT:-$PWD/script-tests} SECS=${SECS:-600} A_SECS=${A_SECS:-150} SPIRV_DIR=${SPIRV_DIR:-$rt/spirv}
exe=$rt/gtav_fast; [ -x "$exe" ] || exe=$rt/gtav
tests=${*:-"sandbox libs trainer fuel speedo zombies patrol pursuit escort chaos vehicle powers action persist turf jobs firstperson photo props controller"}
mkdir -p "$OUT"
total=0
for t in $tests; do
  dir=$OUT/$t; rm -rf "$dir"; mkdir -p "$dir/scripts"
  # The standard libraries are built into the game; LIBS_FROM_DISK=1 tests tools/scripts/lib instead.
  [ "${LIBS_FROM_DISK:-0}" = 1 ] && mkdir -p "$dir/scripts/lib" && cp "$here"/lib/*.lua "$dir/scripts/lib/"
  mkdir -p "$dir/scripts/lib" && cp "$here"/tests/lib/*.lua "$dir/scripts/lib/"
  flags=""
  pad=$dir/pad.txt; : > "$pad"
  case $t in
    sandbox)
      cp "$here/tests/sandbox_test.lua" "$here"/tests/sandbox/*.lua "$dir/scripts/"
      flags="--gtav_scripts_memory_mb=64" ;;
    libs)
      cp "$here/tests/libs_test.lua" "$dir/scripts/" ;;
    controller)
      cp "$here/tests/controller_test.lua" "$dir/scripts/"
      cp "$here/tests/input_rb.txt" "$pad"; A_SECS=0 ;;
    *)
      [ -d "$here/examples/$t" ] || { echo "$t: no such test"; continue; }
      cp -r "$here/examples/$t" "$dir/scripts/$t"
      rm -f "$dir/scripts/$t"/*_test.lua "$dir/scripts/$t/NOTES.md"
      cp "$here/examples/$t"/*_test.lua "$dir/scripts/" ;;
  esac
  s=5; while [ $s -lt "$A_SECS" ]; do echo "$s 0.15 1000 0 0 0 0 0 0" >> "$pad"; s=$((s + 2)); done
  # An input script loops over its length (the end of its last step): a last empty step a day away
  # keeps the A presses from coming back while a test drives a menu (A selects in mod menus).
  [ "$A_SECS" -gt 0 ] && echo "86400 0.1 0 0 0 0 0 0 0" >> "$pad"
  log=$dir/game.log
  for f in /dev/shm/xenia_memory_*; do [ -e "$f" ] && ! fuser -s "$f" 2>/dev/null && rm -f "$f"; done
  echo "== $t"
  (cd "$rt" && GTAV_IGNORE_SETTINGS=1 LD_LIBRARY_PATH=. exec "$exe" --game_data_root="$inst/data/game" \
    --user_data_root="$inst/data/user" --update_data_root="$inst/data/update" --log_file="$log" \
    --gtav_native_spirv_dir="$SPIRV_DIR" --gpu_plugin=xenos --headless=true --log_level=info \
    --mnk_mode=true --mnk_mouse=true --gtav_native=on --gtav_native_hidden=true --audio_mute=true \
    --vsync=false --gtav_native_vsync=false --input_script="$pad" --gtav_scripts_dir="$dir/scripts" \
    --gtav_scripts_test=true $flags ${EXTRA:-} > "$dir/stdout.txt" 2>&1) &
  pid=$!
  waited=0
  while kill -0 $pid 2>/dev/null && [ $waited -lt "$SECS" ]; do
    grep -q "test done" "$log" 2>/dev/null && break
    sleep 5; waited=$((waited + 5))
  done
  sleep 2
  kill -INT $pid 2>/dev/null; sleep 10; kill -KILL $pid 2>/dev/null; wait $pid 2>/dev/null
  grep -oE "\[script [^]]+\] (PASS|FAIL|SKIP) .*|\[script [^]]+\] .*test done.*|\[script [^]]+\] .*(failed|does not load).*" "$log" | sed 's/^/  /'
  fails=$(grep -c "\] FAIL " "$log" 2>/dev/null)
  grep -q "test done" "$log" || { echo "  (no 'test done' line: timed out or crashed, see $log)"; fails=$((fails + 1)); }
  total=$((total + fails))
done
echo "== $total failure(s)"
[ $total -eq 0 ]
