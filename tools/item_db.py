"""Fetch every WoW Forever item from the Battle.net API (static-forever namespace, the item search walked in
ranges of ids) and write MuufoAH/ItemNames.lua: each item's quality and name, and what a vendor pays for it.

Output: ns.ITEM_NAMES = { [id] = "<quality digit><name>" }, ns.ITEM_SELL = { [id] = copper } (vendor sell price,
only when above 0). Environment: BLIZZARD_CLIENT_ID, BLIZZARD_CLIENT_SECRET, REGION (eu), OUT
(MuufoAH/ItemNames.lua), MAX_ID (400000), STEP (1000)."""
import base64
import json
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

REGION = os.environ.get("REGION", "eu")
API = f"https://{REGION}.api.blizzard.com"
NAMESPACE = f"static-forever-{REGION}"
OUT = os.environ.get("OUT", "MuufoAH/ItemNames.lua")
MAX_ID = int(os.environ.get("MAX_ID", "400000"))
STEP = int(os.environ.get("STEP", "1000"))
QUALITY = {"POOR": 0, "COMMON": 1, "UNCOMMON": 2, "RARE": 3, "EPIC": 4, "LEGENDARY": 5, "ARTIFACT": 6, "HEIRLOOM": 7}


def token():
    data = urllib.parse.urlencode({"grant_type": "client_credentials"}).encode()
    req = urllib.request.Request("https://oauth.battle.net/token", data=data)
    auth = f"{os.environ['BLIZZARD_CLIENT_ID']}:{os.environ['BLIZZARD_CLIENT_SECRET']}".encode()
    req.add_header("Authorization", "Basic " + base64.b64encode(auth).decode())
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)["access_token"]


def search(tok, lo, hi, page):
    q = urllib.parse.urlencode({"namespace": NAMESPACE, "id": f"[{lo},{hi}]", "orderby": "id",
                                "_pageSize": 1000, "_page": page})
    req = urllib.request.Request(f"{API}/data/wow/search/item?{q}")
    req.add_header("Authorization", f"Bearer {tok}")
    for attempt in range(5):
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code in (429, 500, 502, 503, 504) and attempt < 4:
                time.sleep(2 * (attempt + 1))
                continue
            raise


def lua_string(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'


def main():
    tok = token()
    items = {}
    for lo in range(1, MAX_ID + 1, STEP):
        hi = lo + STEP - 1
        page = 1
        while True:
            d = search(tok, lo, hi, page)
            for r in d.get("results") or []:
                x = r.get("data") or {}
                name = (x.get("name") or {}).get("en_US")
                if not name:
                    continue
                q = QUALITY.get(((x.get("quality") or {}).get("type") or "").upper(), 1)
                items[x["id"]] = (q, name, int(x.get("sell_price") or 0))
            if page >= (d.get("pageCount") or 1):
                break
            page += 1
    if len(items) < 10000:
        sys.exit(f"only {len(items)} items: not written")
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("-- Every WoW Forever item: quality and name, and what a vendor pays for it, written by\n")
        f.write("-- tools/item_db.py from the Battle.net API (static-forever namespace).\n")
        f.write("local _, ns = ...\nns.ITEM_NAMES = {\n")
        for i in sorted(items):
            q, name, _ = items[i]
            f.write(f"[{i}]={lua_string(str(q) + name)},\n")
        f.write("}\nns.ITEM_SELL = {\n")
        for i in sorted(items):
            if items[i][2] > 0:
                f.write(f"[{i}]={items[i][2]},\n")
        f.write("}\n")
    sold = sum(1 for v in items.values() if v[2] > 0)
    print(f"{len(items)} items, highest id {max(items)}, {sold} with a vendor price")


if __name__ == "__main__":
    main()
