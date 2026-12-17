"""Write MuufoAH/ItemNames.lua: the name and quality of every item, so the Prices tab finds any item by any part of
its name, also items this client has never seen.

Source: the CMaNGOS Classic database (https://github.com/cmangos/classic-db, Full_DB/*.sql.gz), item_template, every
item: WoW Forever's auction house lists items Classic bound on pickup, so none is left out. Each entry is the quality
digit followed by the name ("1Mageweave Cloth").

Usage: python3 tools/item_names.py <ClassicDB_*.sql.gz> [MuufoAH/ItemNames.lua]
"""
import gzip
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from vendor_prices import rows  # noqa: E402

ENTRY, NAME, QUALITY = 0, 3, 5


def lua_string(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def main():
    src = sys.argv[1]
    out = sys.argv[2] if len(sys.argv) > 2 else "MuufoAH/ItemNames.lua"
    sql = gzip.open(src, "rt", encoding="utf-8", errors="replace").read()
    items = []
    for r in rows(sql, "item_template"):
        items.append((int(r[ENTRY]), int(r[QUALITY]), r[NAME]))
    items.sort()
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write("-- Names and qualities of every item, written by tools/item_names.py\n")
        f.write("-- from the CMaNGOS Classic database: quality digit, then the name.\n")
        f.write("local _, ns = ...\nns.ITEM_NAMES = {\n")
        for i, q, name in items:
            f.write(f"[{i}]={lua_string(str(q) + name)},\n")
        f.write("}\n")
    print(f"{len(items)} items")


if __name__ == "__main__":
    main()
