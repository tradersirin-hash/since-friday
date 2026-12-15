"""Write the dock sheet of the weekend guard: which trucks came on Saturday and Sunday.

    python tools/make_docksheet.py path/to/contest-dataset

The contest data stops on Friday, so nobody knows which weekend trucks arrived. This sheet is an
invented answer: about three of four trucks came, some with a few boxes short. The choice depends
only on the shipment id, so the file never changes between runs.
"""
import csv
import hashlib
import sys
from datetime import date, timedelta
from pathlib import Path

WEEKEND = ("2026-12-12", "2026-12-13")
# Shelf life in days on arrival, by part. Packaging has none.
SHELF_LIFE = {
    "PART001": 540, "PART002": 240, "PART003": 120, "PART004": 120, "PART005": 180, "PART006": 240,
    "PART007": 270, "PART008": 300, "PART009": 540, "PART010": 210, "PART011": 210, "PART012": 210,
    "PART013": 180, "PART014": 180, "PART015": 180,
}


def number(text: str) -> int:
    return int(hashlib.sha256(text.encode()).hexdigest()[:8], 16)


def read(path: Path) -> list[dict]:
    with open(path, encoding="utf-8-sig", newline="") as handle:
        return list(csv.DictReader(handle))


def main(dataset: str) -> None:
    source = Path(dataset)
    due = {
        row["ID"]: row["ETA"][:10]
        for row in read(source / "supplyShipments.csv")
        if not row["DeliveryDate"] and row["ETA"][:10] in WEEKEND
    }
    came = {truck for truck in due if number(truck) % 100 < 75}
    target = Path(__file__).resolve().parents[1] / "data" / "dock-sheet.csv"
    with open(target, "w", encoding="utf-8", newline="") as handle:
        out = csv.writer(handle, lineterminator="\n")
        out.writerow(("truck", "arrived", "part", "received", "expires"))
        for line in sorted(read(source / "supplyShipmentLines.csv"), key=lambda r: (due.get(r["ShipmentId"], ""), r["ID"])):
            truck = line["ShipmentId"]
            if truck not in came:
                continue
            arrived = f"{due[truck]} {7 + number(truck) // 100 % 11:02d}:{number(truck) // 1200 % 12 * 5:02d}:00"
            ordered = int(float(line["Quantity"]))
            short = number(line["ID"]) % 12 if number(line["ID"]) // 100 % 5 == 0 else 0
            life = SHELF_LIFE.get(line["ProductId"])
            expires = (date.fromisoformat(due[truck]) + timedelta(days=life)).isoformat() if life else ""
            out.writerow((truck, arrived, line["ProductId"], max(ordered - short, 1), expires))
    print(f"{len(came)} of {len(due)} weekend trucks came")


if __name__ == "__main__":
    main(sys.argv[1])
