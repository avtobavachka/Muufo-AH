"""Look up the stats of every piece of gear on the last auction snapshot, for picking gear by stat (the owner,
20 Dec 2026: the most Stamina and Arcane Resistance he can wear).

Reads the item ids of Data.lua (DATA, the branch "data"'s), asks the Battle.net API for each (the Forever
namespace, else Classic Era's, as tools/item_db.py does), keeps armor and weapons, and writes OUT (gear.json): for
each item its name, quality, kind, slot, required level and every stat the API lists (resistances among them).
Environment: BLIZZARD_CLIENT_ID, BLIZZARD_CLIENT_SECRET, REGION (eu), DATA (Data.lua), OUT (gear.json)."""
import concurrent.futures
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(__file__))
import item_db  # noqa: E402

DATA = os.environ.get("DATA", "Data.lua")
OUT = os.environ.get("OUT", "gear.json")
FOREVER = item_db.NAMESPACE
CLASSIC = item_db.CLASSIC


def ids():
    text = open(DATA, encoding="utf-8").read()
    head = text.split("hs =")[0]
    return sorted({int(m) for m in re.findall(r"^\[(\d+)\]=\{", head, re.M)})


def look(tok, item_id):
    item = item_db.one(tok, item_id, FOREVER) or item_db.one(tok, item_id, CLASSIC)
    if not item:
        return None
    kind = (item.get("item_class") or {}).get("id")
    if kind not in (2, 4):
        return None
    p = item.get("preview_item") or {}
    stats = {}
    for s in p.get("stats") or []:
        t = (s.get("type") or {}).get("type")
        if t:
            stats[t] = s.get("value")
    for r in p.get("resistances") or []:
        t = (r.get("type") or {}).get("type")
        if t:
            stats[t + "_RESISTANCE"] = r.get("value")
    return {
        "id": item_id,
        "name": item.get("name"),
        "quality": (item.get("quality") or {}).get("type"),
        "class": (item.get("item_class") or {}).get("name"),
        "subclass": (item.get("item_subclass") or {}).get("name"),
        "slot": (item.get("inventory_type") or {}).get("name"),
        "level": item.get("required_level"),
        "armor": ((p.get("armor") or {}).get("value")),
        "stats": stats,
        "spells": [((s.get("description")) or "") for s in p.get("spells") or []],
    }


def main():
    tok = item_db.token()
    all_ids = ids()
    print(f"{len(all_ids)} items on the snapshot", flush=True)
    out = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
        for r in pool.map(lambda i: look(tok, i), all_ids):
            if r:
                out.append(r)
    json.dump(out, open(OUT, "w", encoding="utf-8"), ensure_ascii=False)
    print(f"{len(out)} pieces of gear written to {OUT}", flush=True)


if __name__ == "__main__":
    main()
