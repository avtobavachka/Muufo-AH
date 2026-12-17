"""Keep the hourly price snapshots and add the price history to Data.lua.

Each new snapshot (the market price of every item in Data.lua: the weighted average of its cheapest 15% of units,
tools/fetch_prices.py) is saved as HIST_DIR/<time>.mv.txt.gz, snapshots older than KEEP_DAYS and those of the
earlier kind (the lowest listing, <time>.txt.gz) are deleted, and Data.lua gets two more fields:
  hs = the time of the oldest snapshot the averages use (the addon shows "Avg 3 days" until 14 days are there)
  h  = { [itemID] = { usual, lowest, highest, sellTime, buyTime } } over the last 14 days, for items seen in 6 or
       more snapshots. usual follows TradeSkillMaster's AuctionDB: each day's market prices averaged, then the
       days averaged with the recent ones weighing more (each day back weighs DECAY times the day after it);
       lowest and highest are the extremes of the hourly market prices in those days.
       sellTime / buyTime (weekday 1-7 from Monday * 100 + the first hour of a 3-hour block, in UTC; the addon
       shows it in server time; 0 = none)
       is the block where the price is highest / lowest, given only when 14 days of snapshots are there, the block
       is at least 10% away from the item's usual price, it was so in each of the last two weeks on its own, and
       the gap is far beyond the item's hour-to-hour noise (z >= 4 over 56 blocks): a habit of the market, not chance.

Environment: HIST_DIR (default .history), OUT (default Data.lua).
"""
import gzip
import os
import re
import statistics
import sys
from collections import defaultdict
from datetime import datetime
from zoneinfo import ZoneInfo

HIST_DIR = os.environ.get("HIST_DIR", ".history")
OUT = os.environ.get("OUT", "Data.lua")
KEEP_DAYS = 15
WEEK = 7 * 86400
SPAN = 14 * 86400
DECAY = 0.85
MIN_SAMPLES = 6
BEST_SPAN = 14 * 86400
BEST_SAMPLES = 60
BEST_GAIN = 0.10
BEST_WEEK_GAIN = 0.08
BEST_Z = 4.0
TZ = ZoneInfo("UTC")


def read_data(path):
    text = open(path, encoding="utf-8").read()
    m = re.match(r"MuufoAH_PriceData = \{ t = (\d+),", text)
    if not m:
        sys.exit("Data.lua has no header")
    # each entry is { lowest, quantity, listings, market }; the market price when the file has it
    prices = {}
    for i, fields in re.findall(r"^\[(\d+)\]=\{([\d,]+)\}", text, re.M):
        f = fields.split(",")
        prices[int(i)] = int(f[3] if len(f) > 3 else f[0])
    return text, int(m.group(1)), prices


def save(t, prices):
    os.makedirs(HIST_DIR, exist_ok=True)
    with gzip.open(os.path.join(HIST_DIR, f"{t}.mv.txt.gz"), "wt") as f:
        for i in sorted(prices):
            f.write(f"{i} {prices[i]}\n")


def load(now):
    snaps = []
    for name in os.listdir(HIST_DIR):
        path = os.path.join(HIST_DIR, name)
        if re.fullmatch(r"\d+\.txt\.gz", name):
            os.remove(path)  # the earlier kind: the lowest listing, not the market price
            continue
        m = re.fullmatch(r"(\d+)\.mv\.txt\.gz", name)
        if not m:
            continue
        t = int(m.group(1))
        if t < now - KEEP_DAYS * 86400:
            os.remove(path)
            continue
        with gzip.open(path, "rt") as f:
            snaps.append((t, {int(a): int(b) for a, b in (ln.split() for ln in f if ln.strip())}))
    snaps.sort()
    return snaps


def best_time(samples, usual, now, sign):
    """sign +1: the block that sells highest; -1: the block that is cheapest."""
    blocks = defaultdict(list)
    for t, p in samples:
        d = datetime.fromtimestamp(t, TZ)
        blocks[(d.isoweekday(), d.hour // 3 * 3)].append(((now - t) // WEEK, sign * (p / usual - 1)))
    scored = [(statistics.mean(r for _, r in v), k) for k, v in blocks.items() if len(v) >= 2]
    if not scored:
        return 0
    gain, (dow, hour) = max(scored)
    if gain < BEST_GAIN:
        return 0
    every = [r for v in blocks.values() for _, r in v]
    noise = statistics.pstdev(every) / len(blocks[(dow, hour)]) ** 0.5
    if noise > 0 and (gain - statistics.mean(every)) / noise < BEST_Z:
        return 0
    for week in (0, 1):
        gaps = [r for w, r in blocks[(dow, hour)] if w == week]
        if not gaps or statistics.mean(gaps) < BEST_WEEK_GAIN:
            return 0
    return dow * 100 + hour


def main():
    text, now, prices = read_data(OUT)
    save(now, prices)
    snaps = load(now)
    used = [(t, s) for t, s in snaps if t > now - SPAN]
    span_all = now - snaps[0][0] if snaps else 0
    per_all = defaultdict(list)
    for t, s in snaps:
        for i, p in s.items():
            per_all[i].append((t, p))
    rows = []
    for i in sorted(per_all):
        samples = [(t, p) for t, p in per_all[i] if t > now - SPAN]
        if len(samples) < MIN_SAMPLES:
            continue
        days = defaultdict(list)
        for t, p in samples:
            days[(now - t) // 86400].append(p)
        weights = {d: DECAY ** d for d in days}
        usual = round(sum(weights[d] * statistics.mean(ps) for d, ps in days.items()) / sum(weights.values()))
        ps = [p for _, p in samples]
        row = [usual, min(ps), max(ps)]
        if span_all >= BEST_SPAN and len(per_all[i]) >= BEST_SAMPLES and usual > 0:
            sell, buy = best_time(per_all[i], usual, now, 1), best_time(per_all[i], usual, now, -1)
            if sell or buy:
                row += [sell, buy]
        rows.append(f"[{i}]={{{','.join(map(str, row))}}},\n")
    if not text.endswith("} }\n"):
        sys.exit("Data.lua does not end as expected")
    oldest = used[0][0] if used else now
    out = text[: -len("} }\n")] + f"}}, hs = {oldest}, h = {{\n" + "".join(rows) + "} }\n"
    tmp = OUT + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        f.write(out)
    os.replace(tmp, OUT)
    print(f"history: {len(snaps)} snapshots, {len(used)} in the last 14 days, {len(rows)} items with an average")


if __name__ == "__main__":
    main()
