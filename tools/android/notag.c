// libgtav_notag.so: preloaded (LD_PRELOAD, loader/src/install.cpp) into the programs the app
// starts to build the game on the phone (codegen, clang, lld, dxc, XenosRecomp). A started
// program gets Android's heap pointer tagging again, whatever the app's manifest says, and lld
// sometimes drops a tag: "Pointer tag for 0x... was truncated" when linking the game (#48).
// Turning tagging off here, before the program's own initialisers run, leaves every allocation
// untagged (tested on Android 16, Snapdragon 8 Gen 1).
#include <malloc.h>

__attribute__((constructor(101))) static void gtav_no_heap_tags(void) {
  mallopt(M_BIONIC_SET_HEAP_TAGGING_LEVEL, M_HEAP_TAGGING_LEVEL_NONE);
}
