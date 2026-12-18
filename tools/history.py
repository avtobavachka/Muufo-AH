"""Keep the hourly price snapshots and add the price history to Data.lua.

Each new snapshot (the market price of every item in Data.lua: the weighted average of its cheapest 15% of units,
tools/fetch_prices.py) is saved as HIST_DIR/<time>.mv.txt.gz, snapshots older than KEEP_DAYS and those of the
earlier kind (the lowest listing, <time>.txt.gz) are deleted, and Data.lua gets two more fields:
  hs = the time of the oldest snapshot the averages use (the addon shows "Avg 3 days" until 14 days are there)
  h  = { [itemID] = { usual, lowest, highest, sellTime, buyTime } } over the last 14 days, for items seen in 6 or
       more snapshots. usual follows TradeSkillMaster's AuctionDB: each day's market prices averaged, then the
       days averaged with the recent ones weighing more (each day back weighs DECAY times the day after it);
       lowest and highest are the extremes of the hourly market prices ever seen, kept in HIST_DIR/extremes.txt.gz
       (they outlive the snapshots; the owner's call of 18 Dec 2026: lowest and highest are just that).
       sellTime / buyTime: when it sells highest / is cheapest, as day * 100 + hour + 1 (day 1-7 from Monday,
       0 = no day; hour the first of a 3-hour block in UTC, the addon shows it in server time; +1 so 0 = no hour;
       0 as a whole = neither). Day and hour are found apart, each on enough data, over up to KEEP_DAYS of
       snapshots once 14 days are there, with the item's trend taken out first:
         hour: each snapshot against its own day's mean, pooled by 3-hour block over all the days;
         day:  each day's mean against the mean of the days around it (3 each side), pooled by weekday.
       Each is given only when the block / weekday is at least GAIN away, was at least WEEK_GAIN away in every
       week on its own, and stands far beyond the item's noise (z): a habit of the market, not chance. The hour
       needs 2 weeks; the weekday, seen once a week, 3.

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
KEEP_DAYS = 29
WEEK = 7 * 86400
SPAN = 14 * 86400
DECAY = 0.85
MIN_SAMPLES = 6
BEST_SPAN = 14 * 86400
BEST_SAMPLES = 150
GAIN = 0.08
WEEK_GAIN = 0.05
HOUR_Z = 4.0
DAY_Z = 3.0
FULL_DAY = 12  # snapshots a day needs to count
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


def pick(groups, sign, z_needed, min_weeks):
    """groups: key -> [(week, ratio)]. The key whose mean ratio, times sign, is largest, when it is GAIN or more,
    WEEK_GAIN or more in each of at least min_weeks weeks that have it, and z_needed noise units above the rest;
    else None."""
    scored = [(sign * statistics.mean(r for _, r in v), k) for k, v in groups.items() if len(v) >= 2]
    if len(scored) < 2:
        return None
    gain, key = max(scored)
    if gain < GAIN:
        return None
    every = [sign * r for v in groups.values() for _, r in v]
    sd = statistics.pstdev(every)
    noise = sd / len(groups[key]) ** 0.5
    if noise > 0 and (gain - statistics.mean(every)) / noise < z_needed:
        return None
    weeks = defaultdict(list)
    for w, r in groups[key]:
        weeks[w].append(sign * r)
    if len(weeks) < min_weeks or any(statistics.mean(v) < WEEK_GAIN for v in weeks.values()):
        return None
    return key


def extremes(snaps):
    """{item: [lowest, highest]} of the market price ever seen: the kept file, widened by every snapshot."""
    path = os.path.join(HIST_DIR, "extremes.txt.gz")
    ext = {}
    if os.path.exists(path):
        with gzip.open(path, "rt") as f:
            for ln in f:
                parts = ln.split()
                if len(parts) == 3:
                    ext[int(parts[0])] = [int(parts[1]), int(parts[2])]
    for _, s in snaps:
        for i, p in s.items():
            e = ext.get(i)
            if e is None:
                ext[i] = [p, p]
            else:
                e[0], e[1] = min(e[0], p), max(e[1], p)
    tmp = path + ".tmp"
    with gzip.open(tmp, "wt") as f:
        for i in sorted(ext):
            f.write(f"{i} {ext[i][0]} {ext[i][1]}\n")
    os.replace(tmp, path)
    return ext


def best_times(samples, now):
    """(sellTime, buyTime) of one item from its hourly market prices; see the header for the code."""
    days = defaultdict(list)
    for t, p in samples:
        days[t // 86400].append((t, p))
    means = {d: statistics.mean(p for _, p in v) for d, v in days.items() if len(v) >= FULL_DAY}
    if len(means) < 14:
        return 0, 0
    hours = defaultdict(list)
    for d, v in days.items():
        if d not in means or means[d] <= 0:
            continue
        for t, p in v:
            hours[datetime.fromtimestamp(t, TZ).hour // 3 * 3].append(((now - t) // WEEK, p / means[d] - 1))
    weekdays = defaultdict(list)
    for d, m in means.items():
        around = [means[e] for e in range(d - 3, d + 4) if e in means]
        if len(around) < 5:
            continue
        base = statistics.mean(around)
        if base > 0:
            weekdays[datetime.fromtimestamp(d * 86400, TZ).isoweekday()].append(((now - d * 86400) // WEEK, m / base - 1))
    out = []
    for sign in (1, -1):
        h = pick(hours, sign, HOUR_Z, 2)
        # a weekday is seen once a week: it waits for 3 weeks, so two lucky weeks in a row are not taken for a habit
        w = pick(weekdays, sign, DAY_Z, 3) if len(means) >= 21 else None
        out.append((w or 0) * 100 + ((h + 1) if h is not None else 0))
    return out[0], out[1]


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
    ext = extremes(snaps)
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
        low, high = ext.get(i, [min(ps), max(ps)])
        row = [usual, low, high]
        if span_all >= BEST_SPAN and len(per_all[i]) >= BEST_SAMPLES:
            sell, buy = best_times(per_all[i], now)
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
