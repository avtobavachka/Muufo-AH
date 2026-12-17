"""One-off check of what the Battle.net Game Data API gives for WoW Forever: items (name, quality, vendor prices)
and the dungeon journal (instances, bosses, their loot). Prints status codes and a short summary of each answer,
never the token. Run by .github/workflows/probe.yml by hand."""
import base64
import json
import os
import urllib.error
import urllib.parse
import urllib.request

REGION = os.environ.get("REGION", "eu")
API = f"https://{REGION}.api.blizzard.com"
NAMESPACES = [f"static-forever-{REGION}", f"static-classic-{REGION}", f"static-classic1x-{REGION}", f"static-{REGION}"]
PATHS = [
    "/data/wow/item/4338",                    # Mageweave Cloth, in every version
    "/data/wow/item/277042",                  # a WoW Forever item seen on its auction house
    "/data/wow/search/item?id=4338&_pageSize=5",
    "/data/wow/item-class/index",
    "/data/wow/journal-expansion/index",
    "/data/wow/journal-instance/index",
    "/data/wow/journal-encounter/index",
]


def token():
    data = urllib.parse.urlencode({"grant_type": "client_credentials"}).encode()
    req = urllib.request.Request("https://oauth.battle.net/token", data=data)
    auth = f"{os.environ['BLIZZARD_CLIENT_ID']}:{os.environ['BLIZZARD_CLIENT_SECRET']}".encode()
    req.add_header("Authorization", "Basic " + base64.b64encode(auth).decode())
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)["access_token"]


def summary(d):
    if not isinstance(d, dict):
        return str(type(d))
    out = {"keys": sorted(d.keys())[:20]}
    for k in ("name", "quality", "purchase_price", "sell_price", "purchase_quantity", "level", "required_level"):
        if k in d:
            v = d[k]
            out[k] = v.get("en_US", v.get("name", v)) if isinstance(v, dict) else v
    for k in ("results", "instances", "encounters", "tiers", "item_classes", "items"):
        if k in d and isinstance(d[k], list):
            out[k + "_count"] = len(d[k])
            out[k + "_first"] = json.dumps(d[k][:2])[:400]
    return json.dumps(out)[:900]


def main():
    tok = token()
    for ns in NAMESPACES:
        for path in PATHS:
            sep = "&" if "?" in path else "?"
            url = f"{API}{path}{sep}namespace={ns}&locale=en_US"
            req = urllib.request.Request(url)
            req.add_header("Authorization", f"Bearer {tok}")
            try:
                with urllib.request.urlopen(req, timeout=60) as r:
                    print(f"{ns} {path} -> {r.status} {summary(json.load(r))}")
            except urllib.error.HTTPError as e:
                print(f"{ns} {path} -> {e.code}")
            except Exception as e:  # noqa: BLE001
                print(f"{ns} {path} -> {type(e).__name__}")


if __name__ == "__main__":
    main()
