"""Fetch one WoW Forever auction house from the Battle.net API and write it as MuufoAH's Data.lua.

Environment:
  BLIZZARD_CLIENT_ID, BLIZZARD_CLIENT_SECRET  the API client (GitHub secrets)
  REGION       eu (default) or us, kr, tw
  HOUSE_MATCH  words that must all appear in the house's name, case-insensitive (default: "pvp horde")
  RULESET_ID   optional; found through the ruleset index when empty
  LAST_STAMP   the Last-Modified of the snapshot already published; nothing is written when it is the same
  OUT          the file to write (default: Data.lua)

Prints the houses it sees, so a wrong HOUSE_MATCH shows the names to pick from.
Exit code 0 with "unchanged" on stdout when the snapshot is the one already published.
"""
import email.utils
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

REGION = os.environ.get("REGION", "eu")
NAMESPACE = f"dynamic-forever-{REGION}"
API = f"https://{REGION}.api.blizzard.com"


# The market price of one snapshot, the way TradeSkillMaster's AuctionDB describes its market value: the cheapest
# units first; at least the cheapest 15% of all units, at most 30%, and past 15% no further than a jump of more
# than 20% from one price to the next; then the units more than 1.5 standard deviations from their mean are left
# out, and the market price is the mean of the rest.
MIN_SHARE, MAX_SHARE, JUMP, SPREAD = 0.15, 0.30, 1.20, 1.5


def market(listings):
    runs = sorted(listings)  # (unit price, quantity), cheapest first; worked on as runs, never unit by unit
    total = sum(q for _, q in runs)
    lo, hi = max(1, round(total * MIN_SHARE)), max(1, round(total * MAX_SHARE))
    take, got, prev = [], 0, None
    for unit, qty in runs:
        # a run that starts past the first 15% stops the count when its price jumps
        if got >= lo and prev is not None and unit > prev * JUMP:
            break
        n = min(qty, max(lo, hi) - got)
        if n <= 0:
            break
        take.append((unit, n))
        got += n
        prev = unit
    mean = sum(u * n for u, n in take) / got
    sd = (sum(n * (u - mean) ** 2 for u, n in take) / got) ** 0.5
    kept = [(u, n) for u, n in take if abs(u - mean) <= SPREAD * sd] or take
    return round(sum(u * n for u, n in kept) / sum(n for _, n in kept))


def token():
    data = urllib.parse.urlencode({"grant_type": "client_credentials"}).encode()
    req = urllib.request.Request("https://oauth.battle.net/token", data=data)
    cid, secret = os.environ["BLIZZARD_CLIENT_ID"], os.environ["BLIZZARD_CLIENT_SECRET"]
    import base64
    req.add_header("Authorization", "Basic " + base64.b64encode(f"{cid}:{secret}".encode()).decode())
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)["access_token"]


def get(path, tok, since=None):
    sep = "&" if "?" in path else "?"
    req = urllib.request.Request(f"{API}{path}{sep}namespace={NAMESPACE}&locale=en_US")
    req.add_header("Authorization", f"Bearer {tok}")
    if since:
        # the snapshot we already have: Blizzard answers 304 with no body when there is nothing newer
        req.add_header("If-Modified-Since", since)
    with urllib.request.urlopen(req, timeout=120) as r:
        return json.load(r), r.headers.get("Last-Modified")


def ruleset_id(tok):
    if os.environ.get("RULESET_ID"):
        return int(os.environ["RULESET_ID"])
    index, _ = get("/data/wow/ruleset/index", tok)
    ids = [r.get("id") for r in index.get("rulesets", index.get("results", [])) if isinstance(r, dict)]
    ids = [i for i in ids if i is not None]
    if not ids:
        sys.exit(f"No ruleset in the index: {json.dumps(index)[:500]}")
    return ids[0]


def main():
    tok = token()
    rid = ruleset_id(tok)
    houses, _ = get(f"/data/wow/ruleset/{rid}/auctions/", tok)
    listed = houses.get("auctions", [])
    for h in listed:
        print(f"house {h.get('id')}: {h.get('name')}")
    if os.environ.get("HOUSE_ID"):
        match = [h for h in listed if str(h.get("id")) == os.environ["HOUSE_ID"]]
    else:
        words = os.environ.get("HOUSE_MATCH", "pvp horde").lower().split()
        match = [h for h in listed if all(w in str(h.get("name", "")).lower() for w in words)]
    if len(match) != 1:
        # the names do not say which realm type a house serves: show each candidate's own ruleset
        try:
            index, _ = get("/data/wow/ruleset/index", tok)
            print("ruleset index:", json.dumps(index)[:1500])
        except urllib.error.HTTPError as e:
            print(f"ruleset index: {e.code}")
        for r in index.get("rulesets", []):
            try:
                d, _ = get(f"/data/wow/ruleset/{r['id']}", tok)
                d.pop("_links", None)
                print(f"ruleset {r['id']}: {json.dumps(d)[:400]}")
            except urllib.error.HTTPError as e:
                print(f"ruleset {r['id']}: {e.code}")
        try:
            cr, _ = get("/data/wow/connected-realm/index", tok)
            for c in cr.get("connected_realms", [])[:40]:
                cid = c["href"].split("/connected-realm/")[1].split("?")[0]
                d, _ = get(f"/data/wow/connected-realm/{cid}", tok)
                realms = [(x.get("name"), (x.get("type") or {}).get("type"), (x.get("category"))) for x in d.get("realms", [])]
                print(f"connected-realm {cid}: {realms} auctions={json.dumps(d.get('auctions'))[:200]}")
        except urllib.error.HTTPError as e:
            print(f"connected-realm index: {e.code}")
        faction = (os.environ.get("HOUSE_MATCH", "horde").lower().split() or ["horde"])[-1]
        for h in listed:
            if faction in str(h.get("name", "")).lower():
                try:
                    d, _ = get(f"/data/wow/ruleset/{rid}/auctions/{h['id']}", tok)
                    low = {}
                    for a in d.get("auctions") or []:
                        q = a.get("quantity") or 1
                        b = a.get("buyout")
                        i = (a.get("item") or {}).get("id")
                        if b and i:
                            low[i] = min(low.get(i, b // q), b // q)
                    exact = near = seen = 0
                    fp = os.path.join(os.path.dirname(__file__), "fingerprint.txt")
                    if os.path.exists(fp):
                        for pair in open(fp).read().strip().split(";"):
                            i, p = (int(x) for x in pair.split())
                            if i in low:
                                seen += 1
                                exact += low[i] == p
                                near += abs(low[i] - p) <= max(1, p * 0.1)
                    print(f"house {h['id']}: auctions={len(d.get('auctions') or [])} fingerprint seen={seen} exact={exact} within10%={near}")
                except urllib.error.HTTPError as e:
                    print(f"house {h['id']}: {e.code}")
        sys.exit("Set HOUSE_ID to the house of your realm type (see above).")
    house = match[0]

    try:
        data, stamp = get(f"/data/wow/ruleset/{rid}/auctions/{house['id']}", tok, os.environ.get("LAST_STAMP") or None)
    except urllib.error.HTTPError as e:
        if e.code == 304:
            print("unchanged")
            return
        raise
    if stamp and stamp == os.environ.get("LAST_STAMP"):
        print("unchanged")
        return
    try:
        commodities, _ = get(f"/data/wow/ruleset/{rid}/auctions/{house['id']}/commodities", tok)
    except urllib.error.HTTPError as e:
        print(f"no commodities ({e.code})")
        commodities = {}

    listings = {}  # itemID -> [(unit price, quantity), ...]

    def add(item_id, unit, qty):
        if not item_id or not unit or unit <= 0:
            return
        listings.setdefault(item_id, []).append((unit, qty or 1))

    for a in data.get("auctions") or []:
        qty = a.get("quantity") or 1
        buyout = a.get("buyout") or a.get("unit_price") and a["unit_price"] * qty
        if buyout:
            add((a.get("item") or {}).get("id"), buyout // qty, qty)
    for a in commodities.get("auctions") or []:
        add((a.get("item") or {}).get("id"), a.get("unit_price"), a.get("quantity") or 1)

    # itemID -> [lowest unit price, quantity, listings, market price]
    prices = {i: [min(u for u, _ in ls), sum(q for _, q in ls), len(ls), market(ls)] for i, ls in listings.items()}

    when = int(email.utils.parsedate_to_datetime(stamp).timestamp()) if stamp else 0
    name = str(house.get("name", "?")).replace('"', "'")
    out = os.environ.get("OUT", "Data.lua")
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write(f'MuufoAH_PriceData = {{ t = {when}, house = "{name}", p = {{\n')
        for item_id in sorted(prices):
            u, q, n, m = prices[item_id]
            f.write(f"[{item_id}]={{{u},{q},{n},{m}}},\n")
        f.write("} }\n")
    with open(out + ".stamp", "w") as f:
        f.write(stamp or "")
    print(f"written {len(prices)} items from '{house.get('name')}', snapshot {stamp}")


if __name__ == "__main__":
    main()
