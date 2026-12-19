// gtav - Lua scripts that call the game's script commands (natives), a la ScriptHook V.
//
// Scripts are plain Lua 5.4 files in <exe folder>/scripts (gtav_scripts_dir). Each runs as a
// coroutine on the game's main thread, inside one of the game's own script threads (from the
// PLAYER_PED_ID hook in pc_controls.cpp), once per frame, and calls commands by name:
//
//   local ped = N.PLAYER_PED_ID()
//   local x, y, z = Nv.GET_ENTITY_COORDS(ped, true)
//   wait(1000)
//
// See docs/SCRIPTING.md for the API.
#pragma once

#include <cstdint>
#include <string>
#include <vector>

struct PPCContext;

namespace gtav::script {

// Once per game frame, from the frame-pacing hook (main thread).
void NoteFrame();

// From inside a game script command (main thread, a live script thread): runs the Lua scripts,
// at most once per game frame.
void OnScriptThread(PPCContext& ctx, uint8_t* base);

// A script asked for the mouse cursor (mouse.release()): the renderer stops mouse look and shows
// the system cursor until it calls mouse.capture() (or stops). Any thread.
bool WantsCursor();

// The Mods page of the settings menu (native/menu.cpp): what the host runs, and requests back to it.
// Any thread; requests are carried out on the next script frame.
struct ModInfo {
  std::string id;        // folder name, or file name for a single-file mod (scripts/x.lua)
  std::string title, version, author, description;  // mod.ini (title falls back to the id)
  std::string status;    // "running", "waiting", "stopped", "crashed", "off", "needs ..."
  std::string error;     // the first line of the last error, if any
  bool enabled = true;   // not turned off in scripts/mods.ini
  bool folder = false;
  double avg_ms = 0, peak_ms = 0;  // time in the script per frame (peak over the last ~5 s)
  uint32_t calls = 0;              // script commands per frame (average)
};
struct HostInfo {
  bool active = false;   // the host has started (a mod exists and the command table is found)
  std::string dir;       // the mods folder
  double total_ms = 0;   // every mod, per frame
  size_t memory_kb = 0, memory_limit_kb = 0;
  std::vector<ModInfo> mods;
  std::vector<std::string> console;  // console scrollback (newest last)
};
HostInfo Snapshot();

enum class Request { kReloadAll, kReload, kEnable, kDisable, kClearQuarantine, kEval, kClearConsole, kOpenMenu };
void Ask(Request request, const std::string& arg = {});

}  // namespace gtav::script
