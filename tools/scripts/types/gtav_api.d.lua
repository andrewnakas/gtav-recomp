---@meta
-- gtav_api.d.lua: editor autocomplete and type checks for GTA V recomp Lua mods (the host API, see
-- docs/SCRIPTING.md). Not loaded by the game. For VS Code with the Lua extension (LuaLS): add this
-- folder to "Lua.workspace.library", or copy it next to your mod.

---Pauses this script; wait(0) = until the next game frame. ScriptHook spelling: WAIT.
---@param ms? number
function wait(ms) end
WAIT = wait

---A line in the game log, tagged with the mod's name. print() does the same.
---@param ... any
function log(...) end

---The signed 32-bit joaat hash of a name (model names, commands, ...). Same as native.hash.
---@param name string
---@return integer
function joaat(name) end

---This mod's id: its folder name, or its file name for a single-file mod.
---@return string
function script_name() end

---Loads lib/<name>.lua once (the mod's own lib folder, then scripts/lib, then other mods' lib) and
---returns it. Libraries are shared by name between mods.
---@param name string
---@return any
function require(name) end

---One table every mod can read and write, to pass values and functions between mods.
---@type table
shared = {}

---Called every frame after the main chunk returns, if the mod defines it. May wait().
---@type fun()|nil
tick = nil

---Script commands by name: N.NAME(...) returns an integer, Nf a float, Nb a boolean, Nv x, y, z,
---Ns a string. ScriptHook V namespaces (PLAYER.NAME, ENTITY.NAME, ...) work too.
---@type table<string, fun(...): integer>
N = {}
---@type table<string, fun(...): number>
Nf = {}
---@type table<string, fun(...): boolean>
Nb = {}
---@type table<string, fun(...): number, number, number>
Nv = {}
---@type table<string, fun(...): string>
Ns = {}

---@class NativeRef
local NativeRef = {}
---@return integer
function NativeRef:int() end
---@return number
function NativeRef:float() end
---@return boolean
function NativeRef:bool() end
---@return number x, number y, number z
function NativeRef:vec() end

native = {}
---Calls a command by name or hash; returns an integer (callf/callb/callv/calls for other types).
---@param name_or_hash string|integer
---@return integer
function native.call(name_or_hash, ...) end
---@return number
function native.callf(name_or_hash, ...) end
---@return boolean
function native.callb(name_or_hash, ...) end
---@return number, number, number
function native.callv(name_or_hash, ...) end
---@return string
function native.calls(name_or_hash, ...) end
---@param name string
---@return integer
function native.hash(name) end
---True if this version of the game has the command.
---@param name_or_hash string|integer
---@return boolean
function native.exists(name_or_hash) end
---Number of commands in the game's table.
---@return integer
function native.count() end
---An out parameter (int*, float*, BOOL*, Vector3*), with optional start values.
---@return NativeRef
function native.ref(...) end
---Declares a command's types: "r:args", r in i f b v s -, args from i f b s p.
---@param name string
---@param spec string
function native.sig(name, spec) end

key = {}
---@param name string  "F5", "A", "Left Shift", "Keypad 5", "Space", ...
---@return boolean
function key.down(name) end
---@param name string
---@return boolean
function key.pressed(name) end
---@param name string
---@return boolean
function key.released(name) end
---True while any key is held.
---@return boolean
function key.any() end
---Tests only (--gtav_scripts_test=true).
---@param name string
---@param down boolean
function key.inject(name, down) end

mouse = {}
---Cursor position, 0..1 of the window.
---@return number x, number y
function mouse.pos() end
---@param button? "left"|"right"|"middle"
---@return boolean
function mouse.down(button) end
---@param button? "left"|"right"|"middle"
---@return boolean
function mouse.pressed(button) end
---@param button? "left"|"right"|"middle"
---@return boolean
function mouse.released(button) end
---Wheel movement this frame (+ is up).
---@return number
function mouse.wheel() end
---Shows the system cursor instead of mouse look (a menu).
function mouse.release() end
---Gives the mouse back to the game.
function mouse.capture() end
---@return boolean
function mouse.is_free() end

pad = {}
---@alias PadButton "A"|"B"|"X"|"Y"|"LB"|"RB"|"LT"|"RT"|"Back"|"Start"|"LS"|"RS"|"Up"|"Down"|"Left"|"Right"
---@param b PadButton
---@return boolean
function pad.down(b) end
---@param b PadButton
---@return boolean
function pad.pressed(b) end
---@param b PadButton
---@return boolean
function pad.released(b) end
---Stick x, y in -1..1 (up is +).
---@param which "left"|"right"
---@return number x, number y
function pad.stick(which) end
---Trigger 0..1.
---@param which "left"|"right"
---@return number
function pad.trigger(which) end
---@return boolean
function pad.connected() end
---Tests only (--gtav_scripts_test=true).
---@param b PadButton
---@param down boolean
function pad.inject(b, down) end

storage = {}
---A saved setting of this mod (strings, numbers, booleans), or default.
---@param name string
---@param default? any
---@return any
function storage.get(name, default) end
---Saves a setting (nil removes it). At most 256 keys, values up to 4 KB.
---@param name string
---@param value string|number|boolean|nil
function storage.set(name, value) end
---@param name string
---@param default? any
---@return any
function storage.get_shared(name, default) end
---@param name string
---@param value string|number|boolean|nil
function storage.set_shared(name, value) end

world = {}
---Handles of every ped in the loaded world.
---@return integer[]
function world.peds() end
---@return integer[]
function world.vehicles() end
---@return integer[]
function world.objects() end

game = {}
---The game frame counter.
---@return integer
function game.frame() end
---Milliseconds since the scripts started.
---@return number
function game.time() end
---@return "windows"|"linux"|"macos"|"ios"|"android"
function game.platform() end
---The game script the mods run inside this frame.
---@return string
function game.host() end
---The host's API version (mod.ini api = N asks for at least N).
---@return integer
function game.api() end
---@class ModState
---@field id string
---@field title string
---@field version string
---@field status string  "running", "waiting", "finished", "stopped", "crashed", "off", "needs ..."
---@field error string
---Every mod and its state.
---@return ModState[]
function game.mods() end

sound = {}
---@class SoundOptions
---@field volume? number
---@field channel? string
---@field radio? boolean
---Plays sounds/<file> (the mod's own sounds folder first, then scripts/sounds). Returns an id, or
---nil and why.
---@param file string
---@param opts? SoundOptions
---@return integer|nil, string|nil
function sound.play(file, opts) end
---@param target? integer|string
function sound.stop(target) end
---@param target? integer|string
---@return boolean
function sound.playing(target) end
---@param target integer|string
---@param volume number
function sound.volume(target, volume) end
---@param file string
---@param opts? SoundOptions
---@return number
function sound.length(file, opts) end

--- Define in a mod: called every frame after the mod's main chunk has run (it can't wait()).
---@type fun()|nil
tick = nil

--- Define in a mod: called once when the mod stops (turned off, reloaded, removed, or an error),
--- to undo what would outlive it (slow motion, a frozen clock, a camera). It can't wait().
---@type fun()|nil
on_stop = nil
