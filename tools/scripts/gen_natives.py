#!/usr/bin/env python3
"""gen_natives.py: editor stubs (and, from a typed list, command signatures) for the Lua mods, limited
to the script commands this game (the Xbox 360 build) really has.

  1. Dump the game's command hashes: run the game once with --gtav_scripts_dump_natives=true and a
     mod in the scripts folder (any .lua file); it writes logs/native_hashes.txt.
  2. gen_natives.py --hashes logs/native_hashes.txt --shvdn NativeHashes.cs --out tools/scripts/types
     NativeHashes.cs is ScriptHook V .NET's command list (zlib license,
     source/scripting_v3/GTA.Native/NativeHashes.cs in github.com/scripthookvdotnet/scripthookvdotnet):
     names and namespaces only. Writes types/natives.d.lua (LuaLS stubs: PLAYER.PLAYER_PED_ID ...).
  3. For your own use only: --nativedb natives.json (alloc8or's database, which has types but no
     license, so the release does not ship anything made from it) also writes types/natives_sig.lua
     (native.sig for every command, put it in scripts/lib/ to have command types applied
     automatically) and typed stubs.

A command's hash on this build is joaat of its lower-case name; names whose hash isn't in the dump
don't exist here and are left out.
"""
import argparse
import json
import re
import sys
from pathlib import Path


def joaat(name: str) -> int:
    h = 0
    for c in name.lower().encode():
        h = (h + c) & 0xFFFFFFFF
        h = (h + (h << 10)) & 0xFFFFFFFF
        h ^= h >> 6
    h = (h + (h << 3)) & 0xFFFFFFFF
    h ^= h >> 11
    h = (h + (h << 15)) & 0xFFFFFFFF
    return h


def read_hashes(path):
    out = set()
    for line in Path(path).read_text().split():
        out.add(int(line, 16))
    return out


def read_shvdn(path):
    """[(namespace, name)] from NativeHashes.cs: /* NAMESPACE */ comments, then NAME = 0x... lines."""
    ns, out = "MISC", []
    comment = False
    for line in Path(path).read_text(encoding="utf-8", errors="replace").splitlines():
        t = line.strip()
        if t.startswith("/*"):
            comment = True
            continue
        if comment:
            if t.endswith("*/"):
                comment = False
            elif re.fullmatch(r"[A-Z0-9_]+", t):
                ns = t
            continue
        m = re.match(r"([A-Z_][A-Z0-9_]*)\s*=\s*0x[0-9A-Fa-f]+", t)
        if m and not m.group(1).startswith("_0x"):
            out.append((ns, m.group(1)))
    return out


LUA_TYPES = {"int": "integer", "Any": "integer", "Hash": "integer", "Ped": "integer", "Vehicle": "integer",
             "Entity": "integer", "Object": "integer", "Player": "integer", "Cam": "integer", "Blip": "integer",
             "Pickup": "integer", "FireId": "integer", "ScrHandle": "integer", "Interior": "integer",
             "float": "number", "BOOL": "boolean", "const char*": "string", "char*": "string",
             "Vector3": "number, number, number", "void": None}


def sig_letter(t: str, ret=False) -> str:
    t = t.strip()
    if t.endswith("*") and t not in ("const char*", "char*"):
        return "p"
    if t == "float":
        return "f"
    if t == "BOOL":
        return "b"
    if t in ("const char*", "char*"):
        return "s"
    if t == "Vector3":
        return "v" if ret else "f"  # a Vector3 argument is three floats
    if t == "void":
        return "-"
    return "i"


def read_nativedb(path):
    """{(namespace, name): (return type, [(type, name)])} from alloc8or's natives.json."""
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    out = {}
    for ns, cmds in data.items():
        for _hash, c in cmds.items():
            name = c.get("name", "")
            if not name or name.startswith("_0x"):
                continue
            out[(ns, name)] = (c.get("return_type", "Any"), [(p.get("type", "Any"), p.get("name", "p")) for p in c.get("params", [])])
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--hashes", required=True, help="logs/native_hashes.txt from the game")
    ap.add_argument("--shvdn", help="ScriptHook V .NET's NativeHashes.cs (names, zlib)")
    ap.add_argument("--nativedb", help="alloc8or's natives.json (types; for your own use, not shipped)")
    ap.add_argument("--out", required=True, help="output folder")
    a = ap.parse_args()
    have = read_hashes(a.hashes)
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)

    typed = read_nativedb(a.nativedb) if a.nativedb else {}
    names = read_shvdn(a.shvdn) if a.shvdn else []
    if typed:
        known = {n for _, n in names}
        names += [k for k in typed if k[1] not in known]
    if not names:
        sys.exit("give --shvdn and/or --nativedb")

    by_ns, seen = {}, set()
    for ns, name in names:
        if name in seen or joaat(name) not in have:
            continue
        seen.add(name)
        by_ns.setdefault(ns, []).append(name)
    missing = len({n for _, n in names}) - len(seen)

    lines = ["---@meta",
             "-- natives.d.lua: the script commands this game has (the Xbox 360 build), for editor",
             "-- autocomplete. Generated by tools/scripts/gen_natives.py; not loaded by the game.",
             "-- Names: ScriptHook V .NET's command list (zlib license, Copyright (C) 2015 crosire, kagikn)" if a.shvdn else
             "-- Names: alloc8or's native database.",
             f"-- {len(seen)} commands; {missing} names from the list are not in this game.", ""]
    for ns in sorted(by_ns):
        lines.append(f"{ns} = {{}}")
        for name in sorted(by_ns[ns]):
            t = typed.get((ns, name))
            if t:
                ret, params = t
                for ptype, pname in params:
                    lt = "integer" if ptype.endswith("*") and ptype not in ("const char*", "char*") else LUA_TYPES.get(ptype, "any")
                    if ptype == "Vector3":
                        lines.append(f"---@param {pname}X number\n---@param {pname}Y number\n---@param {pname}Z number")
                    else:
                        pn = re.sub(r"\W", "_", pname) or "p"
                        lines.append(f"---@param {pn} {lt}{' NativeRef' if ptype.endswith('*') and ptype not in ('const char*', 'char*') else ''}")
                lr = LUA_TYPES.get(ret, "integer")
                if lr:
                    lines.append(f"---@return {lr}")
                args = []
                for ptype, pname in params:
                    pn = re.sub(r"\W", "_", pname) or "p"
                    args += [pn + "X", pn + "Y", pn + "Z"] if ptype == "Vector3" else [pn]
                lines.append(f"function {ns}.{name}({', '.join(args)}) end")
            else:
                lines.append(f"---@return any")
                lines.append(f"function {ns}.{name}(...) end")
        lines.append("")
    (out / "natives.d.lua").write_text("\n".join(lines) + "\n")
    print(f"natives.d.lua: {len(seen)} commands in {len(by_ns)} namespaces ({missing} not in this game)")

    if typed:
        sig = ["-- natives_sig.lua: argument and return types of every command (native.sig), made by",
               "-- tools/scripts/gen_natives.py from alloc8or's native database. FOR YOUR OWN USE: that",
               "-- database has no license, so this file is not shipped. In scripts/lib/ the game loads it",
               "-- before the mods (--gtav_scripts_auto_sigs).", "local s = native.sig"]
        n = 0
        for (ns, name), (ret, params) in sorted(typed.items(), key=lambda kv: kv[0][1]):
            if joaat(name) not in have:
                continue
            args = "".join("fff" if p[0] == "Vector3" else sig_letter(p[0]) for p in params)
            sig.append(f's("{name}", "{sig_letter(ret, True)}:{args}")')
            n += 1
        (out / "natives_sig.lua").write_text("\n".join(sig) + "\n")
        print(f"natives_sig.lua: {n} signatures (for your own use, don't ship it)")


if __name__ == "__main__":
    main()
