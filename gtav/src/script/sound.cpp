// gtav - sounds for Lua scripts (see sound.h).
//
//   local id = sound.play("mymod/dispatch_01.wav", {radio = true, channel = "radio", volume = 0.9})
//   sound.playing("radio")   -- true while that channel plays or has lines waiting
//   sound.stop("radio")      -- or an id, or nothing for everything
//
// Files are WAV (any rate, 8/16/32-bit, mono or stereo) under scripts/sounds; paths can't leave it. Lines
// on one channel play in order, each after the last ends (radio chatter that doesn't overlap); without a
// channel a sound plays at once. radio = true makes a voice sound like it comes over a police radio:
// band-limited (300-3400 Hz), a little saturated, with hiss and a squelch burst before and after.
// Sounds play on their own SDL audio device stream next to the game's audio, at the volume given (the
// game's volume settings don't apply).

#include "sound.h"

#include <SDL3/SDL.h>

#include <cmath>
#include <cstdint>
#include <deque>
#include <map>
#include <memory>
#include <string>
#include <vector>

#include <rex/logging.h>

#include "lauxlib.h"  // (Lua is built as C++ here, as lua_host.cpp includes it)
#include "lua.h"

namespace gtav::script::sound {
namespace fs = std::filesystem;
namespace {

struct Clip {
  SDL_AudioSpec spec{};     // always F32
  std::vector<float> data;  // interleaved
  double seconds = 0;
};

struct Voice {
  int id = 0;
  std::string channel;
  std::shared_ptr<Clip> clip;
  float volume = 1.0f;
  SDL_AudioStream* stream = nullptr;  // null while waiting on its channel
};

fs::path g_dir;
fs::path g_mod_dir;  // the running mod's folder (SetModDir)
SDL_AudioDeviceID g_device = 0;
bool g_device_failed = false;
std::map<std::string, std::shared_ptr<Clip>> g_clips;  // by file + effect
std::deque<Voice> g_voices;                            // playing and queued, in start order
int g_next_id = 1;

bool OpenDevice() {
  if (g_device) return true;
  if (g_device_failed) return false;
  if (!SDL_InitSubSystem(SDL_INIT_AUDIO) ||
      !(g_device = SDL_OpenAudioDevice(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, nullptr))) {
    REXLOG_WARN("[script] sound: no audio device ({})", SDL_GetError());
    g_device_failed = true;
    return false;
  }
  return true;
}

// A two-pole filter (RBJ cookbook), run in place over one mono buffer.
void Biquad(std::vector<float>& x, float rate, float freq, bool highpass) {
  const float w = 2.0f * 3.14159265f * freq / rate, c = std::cos(w), a = std::sin(w) / (2.0f * 0.7071f);
  const float b0 = highpass ? (1 + c) / 2 : (1 - c) / 2, b1 = highpass ? -(1 + c) : 1 - c, b2 = b0;
  const float a0 = 1 + a, a1 = -2 * c, a2 = 1 - a;
  float x1 = 0, x2 = 0, y1 = 0, y2 = 0;
  for (float& s : x) {
    const float y = (b0 * s + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2) / a0;
    x2 = x1; x1 = s; y2 = y1; y1 = y; s = y;
  }
}

// Police radio: mono, band-limited, saturated, hiss, squelch bursts at both ends.
void Radio(Clip& c) {
  const int ch = c.spec.channels, rate = c.spec.freq;
  const size_t frames = c.data.size() / ch;
  const size_t pre = rate * 12 / 100, post = rate * 18 / 100;  // squelch: 0.12 s before, 0.18 s after
  std::vector<float> m(pre + frames + post, 0.0f);
  for (size_t i = 0; i < frames; ++i) {
    float s = 0;
    for (int k = 0; k < ch; ++k) s += c.data[i * ch + k];
    m[pre + i] = s / ch;
  }
  uint32_t seed = 0x2545F491u;
  auto noise = [&] { seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5; return (seed / 4294967295.0f) * 2 - 1; };
  for (size_t i = 0; i < m.size(); ++i) {
    const bool burst = i < pre || i >= pre + frames;
    m[i] = std::tanh(m[i] * 2.2f) / std::tanh(2.2f) + noise() * (burst ? 0.35f : 0.02f);
  }
  for (int pass = 0; pass < 2; ++pass) {
    Biquad(m, float(rate), 300.0f, true);
    Biquad(m, float(rate), 3400.0f, false);
  }
  for (size_t i = 0; i < pre / 10; ++i) m[i] *= float(i) / (pre / 10);  // no click at the very start
  c.spec.channels = 1;
  c.data = std::move(m);
}

std::shared_ptr<Clip> Load(const std::string& rel, bool radio, std::string& err) {
  const fs::path rp = fs::path(rel).lexically_normal();
  if (rp.is_absolute() || rel.empty() || rp.begin()->string() == "..") {
    err = "sound paths are relative to the sounds folder";
    return nullptr;
  }
  // The mod's own sounds/ folder first, then scripts/sounds.
  std::error_code ec;
  fs::path path = g_dir / rp;
  if (!g_mod_dir.empty() && fs::is_regular_file(g_mod_dir / "sounds" / rp, ec)) path = g_mod_dir / "sounds" / rp;
  const std::string key = path.string() + (radio ? "|radio" : "");
  if (auto it = g_clips.find(key); it != g_clips.end()) return it->second;
  SDL_AudioSpec spec{};
  Uint8* buf = nullptr;
  Uint32 len = 0;
  if (!SDL_LoadWAV(path.string().c_str(), &spec, &buf, &len)) {
    err = std::string("can't load ") + rel + ": " + SDL_GetError();
    return nullptr;
  }
  auto clip = std::make_shared<Clip>();
  clip->spec = {SDL_AUDIO_F32, spec.channels, spec.freq};
  Uint8* out = nullptr;
  int out_len = 0;
  const bool ok = SDL_ConvertAudioSamples(&spec, buf, int(len), &clip->spec, &out, &out_len);
  SDL_free(buf);
  if (!ok) {
    err = std::string("can't convert ") + rel + ": " + SDL_GetError();
    return nullptr;
  }
  clip->data.assign(reinterpret_cast<float*>(out), reinterpret_cast<float*>(out) + out_len / sizeof(float));
  SDL_free(out);
  if (radio) Radio(*clip);
  clip->seconds = double(clip->data.size()) / clip->spec.channels / clip->spec.freq;
  g_clips[key] = clip;
  return clip;
}

bool Start(Voice& v) {
  if (!OpenDevice()) return false;
  v.stream = SDL_CreateAudioStream(&v.clip->spec, nullptr);
  if (!v.stream) return false;
  SDL_SetAudioStreamGain(v.stream, v.volume);
  SDL_PutAudioStreamData(v.stream, v.clip->data.data(), int(v.clip->data.size() * sizeof(float)));
  SDL_FlushAudioStream(v.stream);
  if (!SDL_BindAudioStream(g_device, v.stream)) {
    SDL_DestroyAudioStream(v.stream);
    v.stream = nullptr;
    return false;
  }
  return true;
}

bool Finished(const Voice& v) {
  return v.stream && SDL_GetAudioStreamAvailable(v.stream) <= 0 && SDL_GetAudioStreamQueued(v.stream) <= 0;
}

void Free(Voice& v) {
  if (v.stream) SDL_DestroyAudioStream(v.stream);  // (unbinds it)
  v.stream = nullptr;
}

bool ChannelBusy(const std::string& ch) {
  for (const Voice& v : g_voices)
    if (v.channel == ch) return true;
  return false;
}

// What a Lua argument names: an id (number) or a channel (string); nothing = everything.
template <typename F>
void ForTarget(lua_State* L, int idx, F&& f) {
  for (Voice& v : g_voices) {
    if (lua_isnoneornil(L, idx) || (lua_type(L, idx) == LUA_TNUMBER && v.id == lua_tointeger(L, idx)) ||
        (lua_type(L, idx) == LUA_TSTRING && v.channel == lua_tostring(L, idx)))
      f(v);
  }
}

int Play(lua_State* L) {
  const std::string file = luaL_checkstring(L, 1);
  bool radio = false;
  float volume = 1.0f;
  std::string channel;
  if (lua_istable(L, 2)) {
    lua_getfield(L, 2, "radio"); radio = lua_toboolean(L, -1); lua_pop(L, 1);
    lua_getfield(L, 2, "volume"); if (lua_isnumber(L, -1)) volume = float(lua_tonumber(L, -1)); lua_pop(L, 1);
    lua_getfield(L, 2, "channel"); if (lua_isstring(L, -1)) channel = lua_tostring(L, -1); lua_pop(L, 1);
  }
  std::string err;
  auto clip = Load(file, radio, err);
  if (!clip) {
    lua_pushnil(L);
    lua_pushstring(L, err.c_str());
    return 2;
  }
  Voice v;
  v.id = g_next_id++;
  v.channel = channel;
  v.clip = clip;
  v.volume = volume;
  const bool wait_turn = !channel.empty() && ChannelBusy(channel);
  g_voices.push_back(std::move(v));
  if (!wait_turn && !Start(g_voices.back())) {
    g_voices.pop_back();
    lua_pushnil(L);
    lua_pushfstring(L, "can't play %s: %s", file.c_str(), SDL_GetError());
    return 2;
  }
  lua_pushinteger(L, g_voices.back().id);
  return 1;
}

int Stop(lua_State* L) {
  ForTarget(L, 1, [](Voice& v) { Free(v); v.id = -1; });
  std::erase_if(g_voices, [](const Voice& v) { return v.id < 0; });
  return 0;
}

int Playing(lua_State* L) {
  bool any = false;
  ForTarget(L, 1, [&](Voice&) { any = true; });
  lua_pushboolean(L, any);
  return 1;
}

int Volume(lua_State* L) {
  const float vol = float(luaL_checknumber(L, 2));
  ForTarget(L, 1, [&](Voice& v) {
    v.volume = vol;
    if (v.stream) SDL_SetAudioStreamGain(v.stream, vol);
  });
  return 0;
}

int Length(lua_State* L) {
  std::string err;
  bool radio = false;
  if (lua_istable(L, 2)) {
    lua_getfield(L, 2, "radio");
    radio = lua_toboolean(L, -1);
    lua_pop(L, 1);
  }
  auto clip = Load(luaL_checkstring(L, 1), radio, err);
  if (!clip) {
    lua_pushnil(L);
    lua_pushstring(L, err.c_str());
    return 2;
  }
  lua_pushnumber(L, clip->seconds);
  return 1;
}

}  // namespace

void SetModDir(const fs::path& dir) { g_mod_dir = dir; }

void Register(lua_State* L, const fs::path& dir) {
  g_dir = dir;
  const luaL_Reg lib[] = {{"play", Play},     {"stop", Stop},     {"playing", Playing},
                          {"volume", Volume}, {"length", Length}, {nullptr, nullptr}};
  luaL_newlib(L, lib);
  lua_setglobal(L, "sound");
}

void Update() {
  for (Voice& v : g_voices)
    if (Finished(v)) { Free(v); v.id = -1; }
  std::erase_if(g_voices, [](const Voice& v) { return v.id < 0; });
  // the first waiting line of each free channel starts
  for (Voice& v : g_voices) {
    if (v.stream || v.channel.empty()) continue;
    bool ahead = false;
    for (const Voice& o : g_voices) {
      if (&o == &v) break;
      if (o.channel == v.channel) ahead = true;
    }
    if (!ahead && !Start(v)) v.id = -1;  // (no device: dropped)
  }
  std::erase_if(g_voices, [](const Voice& v) { return v.id < 0; });
}

void StopAll() {
  for (Voice& v : g_voices) Free(v);
  g_voices.clear();
  g_clips.clear();
}

}  // namespace gtav::script::sound
