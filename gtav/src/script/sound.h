// gtav - sounds for Lua scripts: WAV files from scripts/sounds, played on the host's audio device next to
// the game's own audio (SDL mixes them). See sound.cpp and docs/SCRIPTING.md ("Sounds").
#pragma once

#include <filesystem>

struct lua_State;

namespace gtav::script::sound {

// Adds the global table `sound` to a fresh Lua state (sounds come from `dir`).
void Register(lua_State* L, const std::filesystem::path& dir);

// The running mod's folder (empty: none): its sounds/ folder is searched before scripts/sounds.
void SetModDir(const std::filesystem::path& dir);

// Once per frame while scripts run: starts queued lines when a channel frees, drops finished ones.
void Update();

// Stops everything (scripts reloaded).
void StopAll();

}  // namespace gtav::script::sound
