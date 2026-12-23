// gtav - the game's script command table and a VM-faithful way to call its handlers.
#pragma once

#include <cstdint>
#include <string_view>
#include <vector>

#include <rex/ppc/context.h>
#include <rex/ppc/func.h>

namespace gtav::script {

using Handler = void (*)(PPCContext&, uint8_t*);

// The old-gen script command hash: joaat of the lower-case name.
constexpr uint32_t Joaat(std::string_view s) {
  uint32_t h = 0;
  for (char c : s) {
    h += uint8_t(c >= 'A' && c <= 'Z' ? c + 32 : c);
    h += h << 10;
    h ^= h >> 6;
  }
  h += h << 3;
  h ^= h >> 11;
  h += h << 15;
  return h;
}

// Where guest address `a` is on the host. The SDK maps the 0xE0000000 physical view 4 KB higher where
// the host's allocation granularity needs it (Windows, Apple arm64: REX_PHYS_HOST_OFFSET in the
// generated gtav_pch.h); on Linux every view starts at its guest address, and this is base + a.
inline constexpr uint32_t HostOffset(uint32_t a) {
#if defined(_WIN32) || (defined(__APPLE__) && defined(__aarch64__))
  return a >= 0xE0000000u ? 0x1000u : 0u;
#else
  (void)a;
  return 0u;
#endif
}
inline uint8_t* Host(uint8_t* base, uint32_t a) { return base + a + HostOffset(a); }
inline const uint8_t* Host(const uint8_t* base, uint32_t a) { return base + a + HostOffset(a); }

inline uint32_t Load32(const uint8_t* base, uint32_t a) {
  const uint8_t* p = Host(base, a);
  return uint32_t(p[0]) << 24 | uint32_t(p[1]) << 16 | uint32_t(p[2]) << 8 | p[3];
}
inline void Store32(uint8_t* base, uint32_t a, uint32_t v) {
  uint8_t* p = Host(base, a);
  p[0] = uint8_t(v >> 24), p[1] = uint8_t(v >> 16), p[2] = uint8_t(v >> 8), p[3] = uint8_t(v);
}

// Builds the hash -> handler map from the game's own registration table, once, on a background
// thread (the table is complete once the game reaches its first script frame).
void StartNativeScan(uint8_t* base);
enum class ScanState { kNotStarted, kRunning, kReady, kFailed };
ScanState NativeScanState();
size_t NativeCount();

// The handler's guest address for a command hash, or 0 if this version of the game has none.
uint32_t HandlerAddress(uint32_t hash);

// Every command hash in the table, sorted (--gtav_scripts_dump_natives).
std::vector<uint32_t> AllHashes();

// The recompiled function for a guest address (the code table after the image).
Handler HandlerAt(uint8_t* base, uint32_t address);

}  // namespace gtav::script
