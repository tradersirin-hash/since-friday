import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "src" / "python"))

from sincefriday_docksheet import read_sheet  # noqa: E402


class ReadSheet(unittest.TestCase):
    def test_our_own_sheet(self):
        sheet = read_sheet((ROOT / "data" / "dock-sheet.csv").read_text(encoding="utf-8"))
        self.assertEqual((sheet["error"], len(sheet["trucks"])), ("", 20))
        self.assertEqual(sum(line["received"] for truck in sheet["trucks"] for line in truck["lines"]), 6604)

    def test_what_spreadsheets_write(self):
        text = "﻿Truck ; Arrived;PART;Received;Expires\r\n T1;2026-12-12 10:00:00;P1; 5 ;2027-01-01\r\nT1;2026-12-12 10:00:00;P2;7;\r\n;;;;\r\n"
        self.assertEqual(read_sheet(text), {"error": "", "trucks": [{"uid": "T1", "arrived": "2026-12-12 10:00:00", "lines": [
            {"part": "P1", "received": 5, "expires": "2027-01-01"}, {"part": "P2", "received": 7, "expires": ""}]}]})

    def test_a_number_that_is_none_stays_as_it_is(self):
        # SinceFriday.Dock refuses it and names the value.
        self.assertEqual(read_sheet("truck,arrived,part,received,expires\nT,,P,some,")["trucks"][0]["lines"][0]["received"], "some")

    def test_a_file_that_is_no_csv(self):
        self.assertIn("not a CSV file", read_sheet("x" * 200000)["error"])
        self.assertEqual(read_sheet("truck,arrived,part,received,expires\nT,,P,5²,")["trucks"][0]["lines"][0]["received"], "5²")

    def test_missing_columns(self):
        self.assertEqual(read_sheet("truck,part\n1,2")["error"], "The dock sheet has no column arrived, received, expires")
        self.assertTrue(read_sheet("")["error"])


if __name__ == "__main__":
    unittest.main()
