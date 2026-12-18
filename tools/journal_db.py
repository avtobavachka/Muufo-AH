"""Build MuufoAH/JournalData.lua from AtlasLoot Forever's loot tables.

AtlasLoot Forever (GPL-2.0, by sliccer) keeps its loot in
AtlasLootClassic_DungeonsAndRaids/data.lua. That file is Lua written for the
game, so it is run here in lupa with small stand-ins for the game and
AtlasLoot functions it calls, and the tables it fills are read back.

Only the dungeons and raids that are in Forever now are kept (LIVE below).

Usage: ATLASLOOT_VERSION=v1.7.2 python tools/journal_db.py <path to data.lua> [out file]
The version (the "## Version" line of AtlasLoot Forever's toc) is written into the file's first lines, where the
nightly check reads it to know whether there is anything new.
"""
import json
import os
import sys
from pathlib import Path

from lupa import LuaRuntime

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "MuufoAH" / "JournalData.lua"
# the game's own picture of a boss (the dungeon journal's, ui-ej-boss-*), by boss name: file ids found in the
# community listfile of WoW's files (github.com/wowdev/wow-listfile); Forever's own bosses have none
PICTURES = json.loads((ROOT / "tools" / "boss_pictures.json").read_text(encoding="utf-8"))
# drops AtlasLoot does not list yet, each with its public source: "<instance key>|<list name>" -> item ids
EXTRA = {k: v["items"] for k, v in json.loads((ROOT / "tools" / "extra_drops.json").read_text(encoding="utf-8")).items()
         if not k.startswith("_")}
# Wowhead's NPC ids of the bosses AtlasLoot has no look for: the game draws them by id
BOSS_NPCS = {k: v for k, v in json.loads((ROOT / "tools" / "boss_npcs.json").read_text(encoding="utf-8")).items()
             if not k.startswith("_")}
# recipes from no dungeon or raid for the Recipes view: item id -> where they come from
OTHER_RECIPES = {int(k): v["from"] for k, v in json.loads((ROOT / "tools" / "extra_recipes.json").read_text(encoding="utf-8")).items()
                 if not k.startswith("_")}

# The dungeons and raids in Forever now, in the order they are shown, with the
# English name for the ones AtlasLoot names through C_Map.GetAreaInfo.
DUNGEONS = [
    ("Ragefire", "Ragefire Chasm"),
    ("WailingCaverns", "Wailing Caverns"),
    ("TheDeadmines", "The Deadmines"),
    ("TheHallOfThanes", None),
    ("TheRuinsOfLordaeron", None),
    ("ShadowfangKeep", "Shadowfang Keep"),
    ("BlackfathomDeeps", "Blackfathom Deeps"),
    ("TheStockade", "The Stockade"),
    ("ExcavationSiteWetlands", None),
    ("Gnomeregan", "Gnomeregan"),
    ("TheCityOfDalaran", None),
    ("RazorfenKraul", "Razorfen Kraul"),
    ("ScarletMonasteryGraveyard", "Scarlet Monastery: Graveyard"),
    ("ScarletMonasteryLibrary", "Scarlet Monastery: Library"),
    ("ScarletMonasteryArmory", "Scarlet Monastery: Armory"),
    ("ScarletMonasteryCathedral", "Scarlet Monastery: Cathedral"),
    ("TheDrownedCity", None),
    ("RazorfenDowns", "Razorfen Downs"),
    ("Uldaman", "Uldaman"),
    ("TheKrolDokStronghold", None),
    ("Zul'Farrak", "Zul'Farrak"),
    ("Maraudon", "Maraudon"),
    ("TheAlcazPrison", None),
    ("TheTempleOfAtal'Hakkar", "Sunken Temple"),
    ("BlackrockDepths", "Blackrock Depths"),
    ("TheBlackmawHold", None),
    ("LowerBlackrockSpire", "Lower Blackrock Spire"),
    ("UpperBlackrockSpire", "Upper Blackrock Spire"),
    ("DireMaulEast", "Dire Maul: East"),
    ("DireMaulWest", "Dire Maul: West"),
    ("DireMaulNorth", "Dire Maul: North"),
    ("Scholomance", "Scholomance"),
    ("Stratholme", "Stratholme"),
    ("ShapersTerrace", None),
]
RAIDS = [
    ("BarrowDeepsRaid", "Barrow Deeps", 10),
    ("MountHyjal", "Hyjal Summit", 20),
    ("OnyxiasLairNew", "Onyxia's Lair", 40),
]

# AtlasLoot's own words for some lists, as Muufo AH shows them.
RENAME = {
    "Trash Mobs": "Trash",
    "UNCONFIRMED WICH BOSS DROPS THIS": "Boss unknown",
}

STUBS = r"""
local P
local function proxy() return setmetatable({}, P) end
P = {
  __index = function() return proxy() end,
  __call = function() return proxy() end,
  __concat = function(a, b) return (type(a) == "string" and a or "") .. (type(b) == "string" and b or "") end,
}
setmetatable(_G, { __index = function(_, k) return proxy() end })
getfenv = function() return _G end
C_Seasons = nil
UnitFactionGroup = function() return "Alliance" end
FACTION_HORDE, FACTION_ALLIANCE = "Horde", "Alliance"
C_Map = { GetAreaInfo = function(id) return "#" .. id end }
local data = {}
DIFFS = {}
function data:AddDifficulty(name) DIFFS[#DIFFS + 1] = name; return "diff:" .. name end
function data:AddContentType(name) return "content:" .. name end
function data:AddItemTableType(name) return "type:" .. name end
function data:AddExtraItemTableType(name) return "extra:" .. name end
AtlasLoot = {
  ItemDB = { Add = function() return data end },
  Locales = setmetatable({}, { __index = function(_, k) return k end }),
  ReturnForGameVersion = function(a) return a end,
  Data = { ContentPhase = { GetActivePhase = function() return 99 end } },
  GUI = nil,
}
function AtlasLoot:GameVersion_EQ() return false end
function AtlasLoot:GameVersion_GE() return nil end
function AtlasLoot:GameVersion_LT() return nil end
function AtlasLoot:GameVersion_GT() return nil end
function AtlasLoot:GameVersion_LE() return nil end
LOOT = data
"""


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def boss_entries(lua, inst):
    """Each boss (and trash) of an instance: name, npc id and its item ids in order."""
    out = []
    items = inst["items"]
    if items is None:
        return out
    for i in range(1, len(items) + 1):
        b = items[i]
        if b is None or lua.eval("type")(b) != "table":
            continue
        if b["IgnoreAsSource"] or b["TableType"] == "type:Set":
            continue
        name = b["name"]
        if not isinstance(name, str):
            continue
        name = RENAME.get(name.strip(), name.strip())
        ids = []
        for key in ("diff:NORMAL", "diff:20RAID", "diff:40RAID"):
            rows = b[key]
            if rows is None:
                continue
            slots = sorted(k for k in rows.keys() if isinstance(k, int))
            for k in slots:
                row = rows[k]
                if lua.eval("type")(row) != "table":
                    continue
                v = row[2]
                if isinstance(v, int) and v > 0 and v not in ids:
                    ids.append(v)
        if ids:
            npc = b["npcID"]
            if not isinstance(npc, int) or npc == 0:
                npc = BOSS_NPCS.get(name, 0)
            # the creature's look, for its portrait in the game
            display = 0
            d = b["DisplayIDs"]
            if d is not None and lua.eval("type")(d) == "table" and d[1] is not None:
                first = d[1][1] if lua.eval("type")(d[1]) == "table" else d[1]
                if isinstance(first, int):
                    display = first
            out.append((name, npc, ids, display))
    return out


def level_text(inst):
    lr = inst["LevelRange"]
    if lr is None:
        return ""
    lo, hi = lr[2], lr[3]
    if isinstance(lo, int) and isinstance(hi, int):
        return f"{lo}-{hi}"
    return ""


def main():
    src = Path(sys.argv[1])
    out = Path(sys.argv[2]) if len(sys.argv) > 2 else OUT
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(STUBS)
    chunk = lua.eval("load")(src.read_text(encoding="utf-8"), "=data.lua")
    if chunk is None:
        sys.exit("data.lua does not load")
    lua.eval("pcall")(chunk, "AtlasLootClassic_DungeonsAndRaids")
    data = lua.globals().LOOT

    lines = [
        "-- Generated by tools/journal_db.py from AtlasLoot Forever's loot tables",
        "-- (AtlasLoot Forever by sliccer, GPL-2.0). Do not edit by hand.",
        "-- AtlasLoot Forever " + os.environ.get("ATLASLOOT_VERSION", "unknown"),
        "local _, ns = ...",
        "-- { key, name, kind, levels or players, { { boss, npc id, { item ids }, display id, picture file id }, ... } }",
        "ns.JOURNAL = {",
    ]
    total = 0
    missing = []
    for kind, rows in (("d", [(k, n, None) for k, n in DUNGEONS]), ("r", RAIDS)):
        for key, name, players in rows:
            inst = data[key]
            if inst is None:
                missing.append(key)
                continue
            if name is None:
                name = inst["name"]
            size = str(players) if players else level_text(inst)
            bosses = boss_entries(lua, inst)
            for i, (bname, npc, ids, display) in enumerate(bosses):
                for extra in EXTRA.get(key + "|" + bname, []):
                    if extra not in ids:
                        ids.append(extra)
            # an item a boss now has is no longer of an unknown boss
            known = {i for bname, _, ids, _ in bosses if bname != "Boss unknown" for i in ids}
            bosses = [(bname, npc, [i for i in ids if i not in known] if bname == "Boss unknown" else ids, display)
                      for bname, npc, ids, display in bosses]
            bosses = [b for b in bosses if b[0] != "Boss unknown" or b[2]]
            parts = []
            for bname, npc, ids, display in bosses:
                total += len(ids)
                parts.append("{" + lua_str(bname) + "," + str(npc) + ",{" + ",".join(map(str, ids)) + "}," + str(display)
                             + "," + str(PICTURES.get(bname, 0)) + "}")
            lines.append(
                "  {" + ",".join([lua_str(key), lua_str(name), lua_str(kind), lua_str(size)])
                + ",{\n    " + ",\n    ".join(parts) + "}},"
            )
    lines.append("}")
    lines.append("-- recipes from no dungeon or raid, for the Recipes view: [item id] = where they come from")
    lines.append("ns.JOURNAL_OTHER = {")
    for i in sorted(OTHER_RECIPES):
        lines.append("  [" + str(i) + "]=" + lua_str(OTHER_RECIPES[i]) + ",")
    lines.append("}")
    out.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"{out}: {len(DUNGEONS) + len(RAIDS) - len(missing)} instances, {total} drops")
    if missing:
        sys.exit("missing in data.lua: " + ", ".join(missing))


if __name__ == "__main__":
    main()
