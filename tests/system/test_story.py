"""Plays Friday, Monday and the dock sheet on a running Since Friday and compares every number with the
CSV files. Inside the container: docker compose exec sco python3 -m unittest discover -s tests/system

It starts with a reset and ends with one, so notes and receipts you made on the page are gone afterwards.
"""
import json
import os
import sys
import time
import unittest
import urllib.error
import urllib.parse
import urllib.request
from datetime import date, timedelta
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(Path(__file__).resolve().parent))

from csv_oracle import Warehouse, day  # noqa: E402

SITE = os.environ.get("SF_URL", "http://127.0.0.1:52773")
BASE = SITE + "/sincefriday/api/v1/"
FRIDAY, MONDAY = date(2026, 12, 11), date(2026, 12, 14)


def call(path, body=None, method=None, kind="application/json", raw=False):
    """(HTTP status, answer)"""
    data = body if body is None or isinstance(body, bytes) else body.encode() if isinstance(body, str) else json.dumps(body).encode()
    request = urllib.request.Request(BASE + path, data, {"Content-Type": kind} if data is not None else {}, method=method)
    try:
        with urllib.request.urlopen(request, timeout=120) as answer:
            content = answer.read()
            return answer.status, content if raw else json.loads(content)
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read())


def get(path, **query):
    return call(path + ("?" + urllib.parse.urlencode(query) if query else ""))


class Story(unittest.TestCase):
    """The tests run in the order of their names and build on each other, like the days do."""

    @classmethod
    def setUpClass(cls):
        cls.data = Warehouse(ROOT / "dataset")
        status, answer = call("reset", {})
        assert status == 200, answer

    @classmethod
    def tearDownClass(cls):
        call("reset", {})

    def numbers_match(self, today, arrived=()):
        status, page = get("handover")
        self.assertEqual(status, 200)
        self.assertEqual(page["day"]["date"], today.isoformat())
        numbers, data = page["numbers"], self.data
        packable = data.packable(today, arrived)
        due = [o for o in data.open_orders() if data.needs[o["ID"]] and day(o["CommittedShipDate"]) <= today]
        self.assertEqual(numbers["lateOrders"]["value"], data.late(today))
        self.assertEqual(numbers["lateOrders"]["nothingToPack"], data.late_and_nothing_left(today))
        self.assertEqual(numbers["packable"]["part"], len(packable))
        self.assertEqual(numbers["waitingOrders"]["value"], numbers["packable"]["whole"] - len(packable))
        self.assertEqual(numbers["dueNow"]["whole"], len(due))
        self.assertEqual(numbers["dueNow"]["part"], sum(day(o["CommittedShipDate"]) <= today for o in packable))
        self.assertEqual(numbers["revenue"]["value"], data.revenue())
        return page

    def test_1_friday(self):
        page = self.numbers_match(FRIDAY)
        self.assertEqual(page["numbers"]["unshippable"]["part"], self.data.units_that_cannot_ship(FRIDAY))
        self.assertEqual(page["numbers"]["unshippable"]["whole"], self.data.units())
        self.assertEqual(page["trucks"]["overdue"], len(self.data.overdue(FRIDAY)))
        self.assertEqual(len(page["changes"]["open"]), 11)

    def test_2_suppliers(self):
        _, suppliers = get("suppliers")
        self.assertEqual({row["name"] for row in suppliers}, set(self.data.suppliers.values()))
        for row in suppliers:
            self.assertEqual((row["onTime"]["part"], row["onTime"]["whole"]), self.data.on_time("RequestedDeliveryDate", row["name"]))
            self.assertEqual((row["onPromise"]["part"], row["onPromise"]["whole"]), self.data.on_time("CommittedDeliveryDate", row["name"]))

    def test_3_next_lot_for_every_item_and_day(self):
        _, page = get("handover")
        for item in page["items"]:
            for today in (FRIDAY, FRIDAY + timedelta(1), MONDAY, date(2027, 1, 4)):
                _, answer = get("lots/next", item=item["id"], asOf=today)
                expected = self.data.next_lot(item["id"], today)
                found = answer["lot"]["id"] if answer["lot"] else None
                self.assertEqual(found, expected["id"] if expected else None, f"{item['name']} on {today}")

    def test_3_the_21st_day(self):
        # This lot of gingerbread cookies expires on 1 January, exactly 21 days after the Friday.
        line = "d205327a-20e4-4eb7-a7a7-1fb601614e7a"
        _, answer = get("lots/next", item="PART004", asOf="2026-12-11")
        self.assertNotEqual(answer["lot"]["id"], line)
        self.assertEqual(["Exactly 21 days left, the rule asks for more"], [row["reason"] for row in answer["skipped"] if row["id"] == line])
        _, answer = get("lots/next", item="PART004", asOf="2026-12-11", boundary="ship")
        self.assertEqual(answer["lot"]["id"], line)
        _, answer = get("lots/next", item="PART004", asOf="2026-12-10")
        self.assertEqual((answer["lot"]["id"], answer["lot"]["daysLeft"]), (line, 22))
        _, answer = get("lots/next", item="PART004", asOf="2026-12-11", minDays=20)
        self.assertEqual(answer["lot"]["id"], line)

    def test_4_wrong_requests(self):
        for expected, path, body, method in (
            (404, "lots/next?item=PART999", None, None), (400, "lots/next", None, None), (400, "lots/next?item=PART004&asOf=tomorrow", None, None),
            (400, "day", {"date": "2026-12-13"}, None), (400, "settings/minDays", {"value": "many"}, "PUT"), (400, "settings/liveUrl", {"value": "http://example.com"}, "PUT"),
            (400, "trucks/unknown/receipt", {}, None), (400, "dock-sheet", "a,b\n1,2\n", None), (400, "dashboards.pdf?name=Nope", None, None),
            (400, "settings/minDays", {"value": -1}, "PUT"), (400, "settings/minDays", {"value": 1.5}, "PUT"), (400, "settings/dampLimit", {"value": 500}, "PUT"), (400, "settings/indoorTemperature", {"value": "NaN"}, "PUT"), (400, "orders?state=Lost", None, None),
            (400, "dashboards.pdf?sheets=Suppliers,Nope", None, None), (400, "dashboards.pdf?sheets=;,", None, None), (400, "dock-sheet", "x" * 1200000, None), (400, "dock-sheet", "x" * 200000, None)):
            with self.subTest(path=path):
                status, answer = call(path, body, method, "text/csv" if isinstance(body, str) else "application/json")
                self.assertEqual(status, expected, answer)
                self.assertTrue(answer["message"])
        # A form on another web site must not be able to change anything.
        self.assertEqual(call("reset", "x=1", kind="application/x-www-form-urlencoded")[0], 415)

    def test_5_monday(self):
        self.assertEqual(call("day", {"date": "2026-12-14"})[0], 200)
        page = self.numbers_match(MONDAY)
        self.assertEqual(page["numbers"]["unshippable"]["part"], self.data.units_that_cannot_ship(MONDAY))
        self.assertEqual(page["trucks"]["overdue"], len(self.data.overdue(MONDAY)))
        self.assertEqual([len(page["changes"][key]) for key in ("new", "worse", "open", "cleared", "done")], [6, 3, 8, 0, 0])
        self.assertIn("Since Friday: 6 new problems, 3 got worse.", page["headline"])

    def test_5_there_and_back(self):
        """An earlier day opens as it was, however often Sam goes back and forth."""
        for date, changes in (("2026-12-15", None), ("2026-12-14", [6, 3, 8, 0, 0]), ("2026-12-11", [0, 0, 11, 0, 0]), ("2026-12-14", [6, 3, 8, 0, 0])):
            self.assertEqual(call("day", {"date": date})[0], 200)
            page = get("handover")[1]
            self.assertEqual(page["weather"]["error"], "")
            if changes:
                self.assertEqual([len(page["changes"][key]) for key in ("new", "worse", "open", "cleared", "done")], changes, date)

    def test_6_every_issue_gets_advice(self):
        for _ in range(60):
            _, issues = get("issues")
            if all(issue["analysis"]["status"] == "completed" for issue in issues):
                break
            time.sleep(1)
        for issue in issues:
            self.assertEqual(issue["analysis"]["status"], "completed", issue["title"])
            self.assertTrue(issue["analysis"]["recommendation"], issue["title"])
        self.assertEqual(sum(issue["type"] == "DampSpell" for issue in issues), 1)

    def test_7_dock_sheet(self):
        _, sheet = call("dock-sheet/sample", raw=True)
        # Half a pack cannot arrive, and the truck must not count as booked in after that.
        head, first = sheet.decode().splitlines()[:2]
        cells = first.split(",")
        cells[3] = "1.5"
        status, answer = call("dock-sheet", f"{head}\n{','.join(cells)}\n", kind="text/csv")
        self.assertEqual((status, answer["message"]), (400, "Not a number of units: 1.5"))
        status, answer = call("dock-sheet", sheet.decode(), kind="text/csv")
        self.assertEqual((status, answer["trucks"], answer["errors"]), (200, 20, []))
        rows = [line.split(",") for line in sheet.decode().splitlines()[1:]]
        self.assertEqual(answer["units"], sum(int(row[3]) for row in rows))
        page = self.numbers_match(MONDAY, [(row[2], int(row[3])) for row in rows])
        self.assertEqual(page["numbers"]["dueNow"], {"value": 140, "part": 140, "whole": 140})
        self.assertEqual([len(page["changes"][key]) for key in ("new", "worse", "open", "cleared", "done")], [1, 3, 4, 9, 0])
        # A second time nothing happens.
        _, again = call("dock-sheet", sheet.decode(), kind="text/csv")
        self.assertEqual((again["trucks"], again["skipped"]), (0, 20))

    def test_8_close_with_a_note(self):
        _, issues = get("issues")
        lot = next(issue for issue in issues if issue["type"] == "ProductInventory")
        self.assertEqual(call(f"issues/{lot['uid']}/close", {"note": ""})[0], 400)
        self.assertEqual(call(f"issues/{lot['uid']}/close", {"note": "Moved to the staff shop"})[0], 200)
        _, page = get("handover")
        self.assertEqual([(issue["uid"], issue["note"]) for issue in page["changes"]["done"]], [(lot["uid"], "Moved to the staff shop")])

    def test_9_paper(self):
        for path, pages in (("handover.pdf", None), ("dashboards.pdf", 1), ("dashboards.pdf?layout=pages", 7), ("dashboards.pdf?sheets=Suppliers,Week;Stock", 2)):
            status, pdf = call(path, raw=True)
            self.assertEqual(status, 200)
            self.assertTrue(pdf.startswith(b"%PDF-1.4") and pdf.endswith(b"%%EOF\n"), path)
            if pages:
                self.assertIn(f"/Count {pages} ".encode(), pdf, path)


if __name__ == "__main__":
    unittest.main()
