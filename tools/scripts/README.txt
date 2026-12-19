Mods (Lua scripts)
==================

This folder holds mods: Lua scripts that call the game's own script commands, the way ScriptHook V
mods do on PC. The game runs every mod in it, and reloads a mod when you save its files.

Installing a mod
  - A mod is a folder with main.lua in it (and maybe lib/, sounds/ and mod.ini), or a single .lua
    file. Put it here, in this scripts folder.
  - The release comes with example mods, all off: copy a folder from mods-examples/ (next to the
    game) into this folder, for example mods-examples/trainer -> scripts/trainer. F4 then opens the
    trainer; each example's NOTES.md has its keys.
  - Mods start a few seconds after a save loads.

Turning mods on and off
  - The settings menu (F1; controller RB + Back; phones: the Menu button) has a Mods page: every
    mod, whether it runs, what it costs per frame, its last error, a box to turn it off, Reload
    buttons, and (on computers) a Lua console.
  - Turned-off mods are listed in mods.ini here. --gtav_scripts=false turns every mod off.

When something goes wrong
  - A mod that fails stops on its own (the others keep running); the reason is in the game's log
    (logs/ next to the game) and on the Mods page.
  - A mod that crashes the game is turned off at the next start (quarantine.txt here) until its
    files change, or until "Retry crashed mods" on the Mods page.
  - Mods can change your save (money, stats, missions): keep a backup of your save.

Where this folder is
  - Windows and Linux: next to the game (gtav_fast).
  - Mac: in the game folder you picked in the setup window.
  - Android: Android/data/<the app>/files/scripts on the phone's storage (adb push, or a file
    manager that can open Android/data).
  - iPhone: the app's Documents/scripts (the Files app, or Finder file sharing).

Writing mods: docs/SCRIPTING.md in the source (https://github.com/andrewnakas/gtav-recomp).
types/ next to the game has editor autocomplete files for the Lua extension of VS Code.
