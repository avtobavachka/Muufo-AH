"""Write MuufoAH/VendorPrices.lua: what merchants sell items for, so a recipe's cost uses the merchant's price
from the first day, before you have visited that merchant (a visit still replaces it with what you pay there).

Source: the CMaNGOS Classic database (https://github.com/cmangos/classic-db, Full_DB/*.sql.gz): every item a
vendor sells without a stock limit (npc_vendor and npc_vendor_template, maxcount 0), at item_template's
BuyPrice for BuyCount items, as copper for one.

Usage: python3 tools/vendor_prices.py <ClassicDB_*.sql.gz> [MuufoAH/VendorPrices.lua]
"""
import gzip
import sys


def rows(sql, table):
    head = f"INSERT INTO `{table}` VALUES"
    for line in sql.split("\n"):
        if not line.startswith(head):
            continue
        s, i = line[len(head):].strip().rstrip(";"), 0
        while i < len(s):
            if s[i] != "(":
                i += 1
                continue
            i += 1
            row, cur, quoted = [], "", False
            while True:
                c = s[i]
                if quoted:
                    if c == "\\":
                        cur += s[i + 1]
                        i += 2
                        continue
                    if c == "'":
                        quoted = False
                    else:
                        cur += c
                    i += 1
                    continue
                if c == "'":
                    quoted = True
                elif c == ",":
                    row.append(cur)
                    cur = ""
                elif c == ")":
                    row.append(cur)
                    i += 1
                    break
                else:
                    cur += c
                i += 1
            yield row


def main():
    src = sys.argv[1]
    out = sys.argv[2] if len(sys.argv) > 2 else "MuufoAH/VendorPrices.lua"
    sql = gzip.open(src, "rt", encoding="utf-8", errors="replace").read()
    # item_template: entry, class, subclass, name, displayid, Quality, Flags, BuyCount, BuyPrice, ...
    items = {int(r[0]): (r[3], max(int(r[7]), 1), int(r[8])) for r in rows(sql, "item_template")}
    unlimited = set()
    for table in ("npc_vendor", "npc_vendor_template"):
        for r in rows(sql, table):
            if int(r[2]) == 0:
                unlimited.add(int(r[1]))
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write("-- What merchants sell items for (copper for one), written by tools/vendor_prices.py from the\n")
        f.write("-- CMaNGOS Classic database. A merchant you visit replaces these with what you pay there.\n")
        f.write("local _, ns = ...\nns.VENDOR_BUY = {\n")
        n = 0
        for i in sorted(unlimited):
            if i not in items or items[i][2] <= 0:
                continue
            name, count, price = items[i]
            each = round(price / count, 2)
            f.write(f"[{i}]={int(each) if each == int(each) else each}, -- {name}\n")
            n += 1
        f.write("}\n")
    print(f"{n} items")


if __name__ == "__main__":
    main()
