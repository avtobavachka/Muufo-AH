"""Fetch every WoW Forever item from the Battle.net API (static-forever namespace, the item search walked in
ranges of ids) and write MuufoAH/ItemNames.lua: each item's quality and name, and what a vendor pays for it.

The Forever namespace leaves items out (some 3000 of those on its own auction house), so every id it missed from
EXTRA_IDS (files of ids or Data.lua files, space separated: the Classic item ids in tools/classic_item_ids.txt and
the last auction snapshot) is asked of the Classic Era namespace (static-classic1x), and what is still missing
is named from Polestar's forever-db (POLESTAR_ITEMS, its data/item.jsonl, read from the WoW Forever client;
GPL-3.0, https://github.com/fitzforge/polestar), with common quality until the game says otherwise.

With UPDATE=1 nothing is searched: the list in OUT is read back, and only what it lacks is added (Polestar's new
items, and the auction's items it cannot name, each asked alone); the file is written only when something was
added. That is the daily run; the whole walk is done once, by hand.

Output: ns.ITEM_NAMES = { [id] = "<quality digit><name>" }, ns.ITEM_SELL = { [id] = copper } (vendor sell price,
only when above 0). Environment: BLIZZARD_CLIENT_ID, BLIZZARD_CLIENT_SECRET, REGION (eu), OUT
(MuufoAH/ItemNames.lua), MAX_ID (400000), STEP (1000), EXTRA_IDS."""
import base64
import concurrent.futures
import json
import re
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
            with urllib.request.urlopen(req, timeout=20) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code in (429, 500, 502, 503, 504) and attempt < 4:
                time.sleep(2 * (attempt + 1))
                continue
            raise
        except (urllib.error.URLError, TimeoutError, OSError):
            if attempt < 4:
                time.sleep(2 * (attempt + 1))
                continue
            raise


CLASSIC = f"static-classic1x-{REGION}"


def one(tok, item_id, namespace=CLASSIC):
    q = urllib.parse.urlencode({"namespace": namespace, "locale": "en_US"})
    req = urllib.request.Request(f"{API}/data/wow/item/{item_id}?{q}")
    req.add_header("Authorization", f"Bearer {tok}")
    for attempt in range(5):
        try:
            with urllib.request.urlopen(req, timeout=15) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return None
            if e.code in (429, 500, 502, 503, 504) and attempt < 4:
                time.sleep(2 * (attempt + 1))
                continue
            return None
        except Exception:  # noqa: BLE001
            time.sleep(1)
    return None


def auction_ids():
    ids = set()
    for path in os.environ.get("EXTRA_IDS", "").split():
        if os.path.exists(path):
            text = open(path, encoding="utf-8").read()
            if text.startswith("MuufoAH_PriceData"):
                ids.update(int(i) for i in re.findall(r"^\[(\d+)\]=", text, re.M))
    return ids


def extra_ids():
    ids = set()
    for path in os.environ.get("EXTRA_IDS", "").split():
        if not os.path.exists(path):
            continue
        text = open(path, encoding="utf-8").read()
        if text.startswith("MuufoAH_PriceData"):
            ids.update(int(i) for i in re.findall(r"^\[(\d+)\]=", text, re.M))
        else:
            ids.update(int(i) for i in text.split())
    return ids


def lua_string(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'


def read_back(path):
    """The list already written: {id: (quality, name, sell)}."""
    text = open(path, encoding="utf-8").read()
    names, sells = text.split("ns.ITEM_SELL = {", 1) if "ns.ITEM_SELL = {" in text else (text, "")
    sell = {int(i): int(v) for i, v in re.findall(r"^\[(\d+)\]=(\d+),", sells, re.M)}
    items = {}
    for i, body in re.findall(r'^\[(\d+)\]="((?:[^"\\]|\\.)*)",', names, re.M):
        body = body.replace('\\"', '"').replace("\\\\", "\\")
        items[int(i)] = (int(body[0]), body[1:], sell.get(int(i), 0))
    return items


def main():
    tok = token()
    update = os.environ.get("UPDATE") == "1"
    items = read_back(OUT) if update else {}
    before = len(items)
    started = time.time()
    for lo in ([] if update else range(1, MAX_ID + 1, STEP)):
        if lo % 50000 == 1:
            print(f"search at {lo}, {len(items)} items, {round(time.time() - started)} s", flush=True)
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
    searched = len(items)
    missing = sorted(extra_ids() - set(items))
    if update:
        # the daily run asks only for the auction's unnamed items, both namespaces each
        missing = [i for i in missing if i in auction_ids()]
    print(f"search done: {len(items)} items, {round(time.time() - started)} s; asking {len(missing)} alone", flush=True)
    with concurrent.futures.ThreadPoolExecutor(8) as pool:
        ask = (lambda i: one(tok, i, NAMESPACE) or one(tok, i)) if update else (lambda i: one(tok, i))
        for n, (item_id, x) in enumerate(zip(missing, pool.map(ask, missing)), 1):
            if n % 1000 == 0:
                print(f"alone {n} of {len(missing)}, {round(time.time() - started)} s", flush=True)
            if not x or not x.get("name"):
                continue
            q = QUALITY.get(((x.get("quality") or {}).get("type") or "").upper(), 1)
            items[item_id] = (q, x["name"], int(x.get("sell_price") or 0))
    classic = len(items) - searched
    polestar = 0
    path = os.environ.get("POLESTAR_ITEMS", "")
    if path and os.path.exists(path):
        for line in open(path, encoding="utf-8"):
            x = json.loads(line)
            if x.get("id") not in items and x.get("name") and not x["name"].startswith("OLD"):
                items[x["id"]] = (1, x["name"], 0)
                polestar += 1
    print(f"Forever search {searched}, Classic Era {classic} of {len(missing)} asked, forever-db {polestar}")
    if update and len(items) == before:
        print(f"nothing new ({before} items)")
        return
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
