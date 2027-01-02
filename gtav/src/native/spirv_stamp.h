// SPIR-V made by an older shader translation is thrown away and translated again on use.
// kSpirvStamp changes with every change to what a shader translates to (xenosrecomp-gtav.patch,
// constant_array_fix.h, the DXC arguments); the stamp file sits in the SPIR-V folder. Shared by the
// game (shader_compiler.cpp) and the launcher's phone shader translation (loader/src/install.cpp).
#pragma once

#include <filesystem>
#include <fstream>
#include <iterator>
#include <string>
#include <system_error>

namespace gtav::native {

// 0.6.0: co-issued ALU ops read their sources first (#26), pixel constants to c255 and constant
// arrays widened to their declared size (#62).
inline constexpr char kSpirvStamp[] = "spirv-0.6.0-1";

// 0.5.0 and older know no stamp: started again after a newer version (going back because of a problem),
// they fill the emptied folder with their own translation under the newer version's stamp (#92: no
// sunlight and the sea band were back). The translated HLSL next to it tells: since 0.6.0 the
// far-ocean shader reads co-issued sources first. Nothing to read (not translated yet): not older.
inline bool OlderVersionWasHere(const std::filesystem::path& dir) {
  namespace fs = std::filesystem;
  std::error_code ec;
  constexpr char kName[] = "ps_888C2E69C21C4DF0";
  if (!fs::exists(dir / (std::string(kName) + ".spv"), ec)) return false;
  std::ifstream in{dir.parent_path() / "shader_cache" / (std::string(kName) + ".hlsl"), std::ios::binary};
  if (!in) return false;
  const std::string text((std::istreambuf_iterator<char>(in)), std::istreambuf_iterator<char>());
  return !text.empty() && text.find("coissue") == std::string::npos;
}

// True when `dir` holds SPIR-V of an older translation (it is then emptied and stamped). An empty
// or new folder is only stamped.
inline bool RefreshSpirvDir(const std::filesystem::path& dir) {
  namespace fs = std::filesystem;
  std::error_code ec;
  fs::create_directories(dir, ec);
  const fs::path stamp = dir / "translation.txt";
  std::string have;
  if (std::ifstream in{stamp}) std::getline(in, have);
  if (have == kSpirvStamp && !OlderVersionWasHere(dir)) return false;
  bool removed = false;
  for (fs::directory_iterator it{dir, ec}, end; !ec && it != end; it.increment(ec)) {
    const fs::path& p = it->path();
    const auto ext = p.extension();
    if (ext == ".spv" || ext == ".indirect" || ext == ".tmp") removed |= fs::remove(p, ec);
  }
  std::ofstream{stamp, std::ios::trunc} << kSpirvStamp << "\n";
  return removed;
}

}  // namespace gtav::native
