import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "src" / "python"))

from sincefriday_plan import allocate  # noqa: E402

RECIPES = {"basket": {"canes": 2, "nuts": 1}}


class Allocate(unittest.TestCase):
    def test_oldest_lot_first_and_lots_without_a_date_last(self):
        lots = [("canes", "no date", None, 5), ("canes", "late", 200, 5), ("canes", "early", 100, 3)]
        plans, shortages = allocate([("A", 1, 1, {"canes": 10})], {}, lots)
        self.assertEqual(plans["A"]["picks"], [("canes", "early", 3), ("canes", "late", 5), ("canes", "no date", 2)])
        self.assertEqual(shortages, {})

    def test_a_basket_needs_all_its_parts(self):
        plans, shortages = allocate([("A", 1, 1, {"basket": 3})], RECIPES, [("canes", "c", 100, 6), ("nuts", "n", 100, 2)])
        self.assertFalse(plans["A"]["ready"])
        self.assertEqual((plans["A"]["waits_for"], plans["A"]["missing"]), ("nuts", {"nuts": 1}))
        self.assertEqual(plans["A"]["picks"], [])
        self.assertEqual(shortages["nuts"], {"on_shelf": 2, "needed": 3, "waiting": ["A"]})

    def test_a_waiting_order_leaves_the_stock_to_the_next_one(self):
        orders = [("big", 1, 1, {"canes": 9}), ("small", 2, 1, {"canes": 4})]
        plans, _ = allocate(orders, {}, [("canes", "c", 100, 5)])
        self.assertEqual((plans["big"]["ready"], plans["small"]["ready"]), (False, True))

    def test_the_ship_date_decides_then_the_day_the_order_was_placed(self):
        orders = [("C", 5, 1, {"canes": 1}), ("B", 4, 9, {"canes": 1}), ("A", 4, 2, {"canes": 1})]
        plans, _ = allocate(orders, {}, [("canes", "c", 100, 2)])
        self.assertEqual([name for name in "ABC" if plans[name]["ready"]], ["A", "B"])

    def test_empty_lots_are_never_picked(self):
        plans, _ = allocate([("A", 1, 1, {"canes": 1})], {}, [("canes", "empty", 1, 0), ("canes", "full", 2, 1)])
        self.assertEqual(plans["A"]["picks"], [("canes", "full", 1)])


if __name__ == "__main__":
    unittest.main()
