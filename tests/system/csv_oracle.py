"""The same numbers once more, straight from the CSV files of the contest, without IRIS.

Written apart from the application on purpose: it shares no code with src/, so a mistake in a rule
cannot hide in both places.
"""
import csv
from collections import Counter, defaultdict
from datetime import date, timedelta
from pathlib import Path

MIN_DAYS = timedelta(days=21)


class Warehouse:
    def __init__(self, folder):
        folder = Path(folder)

        def read(name):
            with open(folder / f"{name}.csv", encoding="utf-8-sig", newline="") as file:
                return list(csv.DictReader(file))

        self.trucks = read("supplyShipments")
        self.truck_lines = read("supplyShipmentLines")
        self.lots = read("productInventory")
        self.orders = {row["ID"]: row for row in read("salesOrders")}
        self.order_lines = read("salesOrderLines")
        self.suppliers = {row["ID"]: row["Name"] for row in read("suppliers")}
        self.recipe = defaultdict(dict)
        for row in read("BOM"):
            if (row["Is Alternate"] or "NO").upper() == "NO":
                self.recipe[row["ProductId"]][row["ItemId"]] = float(row["Quantity"])
        shipped = Counter()
        for row in read("salesShipmentLines"):
            shipped[row["OrderLineId"]] += float(row["Quantity"])
        self.needs = defaultdict(Counter)  # open order -> part -> units
        for row in self.order_lines:
            left = float(row["Quantity"]) - shipped[row["ID"]]
            if self.orders[row["OrderId"]]["Status"] in ("Open", "PartialShip") and left > 0:
                for part, quantity in self.recipe[row["ProductId"]].items():
                    self.needs[row["OrderId"]][part] += quantity * left

    # suppliers

    def on_time(self, target, supplier=None):
        """(trucks on time, delivered trucks); target is RequestedDeliveryDate or CommittedDeliveryDate."""
        delivered = [t for t in self.trucks if t["DeliveryDate"] and supplier in (None, self.suppliers[t["SupplierId"]])]
        return sum(day(t["DeliveryDate"]) <= day(t[target]) for t in delivered), len(delivered)

    def overdue(self, today):
        return [t for t in self.trucks if not t["DeliveryDate"] and day(t["ETA"]) < today]

    # lots

    def units_that_cannot_ship(self, today):
        return round(sum(float(lot["Quantity"]) for lot in self.lots if not ships(lot, today)))

    def units(self):
        return round(sum(float(lot["Quantity"]) for lot in self.lots))

    def next_lot(self, part, today):
        """The bin Sam walks to: earliest expiry date with more than 21 days left."""
        usable = [lot for lot in self.lots if lot["ProductId"] == part and lot["ExpirationDate"] and ships(lot, today)]
        return min(usable, key=lambda lot: (lot["ExpirationDate"], lot["id"]), default=None)

    # orders

    def open_orders(self):
        return [o for o in self.orders.values() if o["Status"] in ("Open", "PartialShip")]

    def late(self, today):
        return sum(day(o["CommittedShipDate"]) < today for o in self.open_orders())

    def late_and_nothing_left(self, today):
        return sum(day(o["CommittedShipDate"]) < today and not self.needs[o["ID"]] for o in self.open_orders())

    def packable(self, today, arrived=()):
        """Open orders that can be packed completely, served by committed ship date."""
        shelf = Counter()
        for lot in self.lots:
            if ships(lot, today):
                shelf[lot["ProductId"]] += float(lot["Quantity"])
        for part, quantity in arrived:
            shelf[part] += quantity
        done = []
        for order in sorted(self.open_orders(), key=lambda o: (o["CommittedShipDate"], o["PlacedDate"], o["ID"])):
            need = self.needs[order["ID"]]
            if need and all(shelf[part] >= quantity for part, quantity in need.items()):
                shelf.subtract(need)
                done.append(order)
        return done

    def revenue(self):
        return round(sum(float(row["Value"]) for row in self.order_lines), 2)


def day(text):
    return date.fromisoformat(text[:10])


def ships(lot, today):
    return not lot["ExpirationDate"] or day(lot["ExpirationDate"]) - today > MIN_DAYS
