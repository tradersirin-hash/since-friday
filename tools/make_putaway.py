"""Give every lot of the contest data a zone and a bin. Writes data/putaway.csv.

    python tools/make_putaway.py path/to/productInventory.csv

The choice depends only on the lot id, so the file never changes between runs.
"""
import csv
import hashlib
import sys
from pathlib import Path

# Share of lots per zone, in percent. The dock floor holds what arrived last.
SHARES = (("DOCK", 10), ("A", 15), ("B", 30), ("C", 30), ("DRY", 15))


def place(lot_id: str) -> tuple[str, str]:
    number = int(hashlib.sha256(lot_id.encode()).hexdigest()[:8], 16)
    share, bin_number = number % 100, number // 100 % 24 + 1
    for zone, percent in SHARES:
        if share < percent:
            return zone, f"{zone}-{bin_number:02d}"
        share -= percent
    raise AssertionError("shares must add up to 100")


def main(inventory: str) -> None:
    target = Path(__file__).resolve().parents[1] / "data" / "putaway.csv"
    with open(inventory, encoding="utf-8-sig", newline="") as source, open(target, "w", encoding="utf-8", newline="") as out:
        writer = csv.writer(out, lineterminator="\n")
        writer.writerow(("lot", "zone", "bin"))
        for row in csv.DictReader(source):
            writer.writerow((row["id"], *place(row["id"])))


if __name__ == "__main__":
    main(sys.argv[1])
