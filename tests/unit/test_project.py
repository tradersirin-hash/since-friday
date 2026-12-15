"""Things that break quietly: the API description, limits of SCO, checksums, links in the documents."""
import csv
import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CLASSES = ROOT / "src" / "cls"


class Project(unittest.TestCase):
    def test_the_api_description_lists_every_route(self):
        source = (CLASSES / "SinceFriday" / "API.cls").read_text(encoding="utf-8")
        routes = {(re.sub(r":(\w+)", r"{\1}", url), method.lower()) for url, method in re.findall(r'<Route Url="/v1([^"]+)" Method="(\w+)"', source)}
        paths = json.loads((ROOT / "web" / "openapi.json").read_text(encoding="utf-8"))["paths"]
        self.assertEqual(routes, {(url, method) for url, methods in paths.items() for method in methods})

    def test_kpi_descriptions_fit(self):
        # SCO raises no issue for a KPI with a longer description (sco-bug-reports, 15).
        source = (CLASSES / "SinceFriday" / "Analytics.cls").read_text(encoding="utf-8")
        descriptions = re.findall(r'"description": *"([^"]+)"', source)
        self.assertGreaterEqual(len(descriptions), 9)
        for text in descriptions:
            self.assertLessEqual(len(text), 128, text)

    def test_every_cube_has_a_listing(self):
        # An issue KPI on a cube without one stops SCO's minute task (sco-bug-reports, 39).
        for file in (CLASSES / "SinceFriday" / "Cube").glob("*.cls"):
            self.assertIn("defaultListing=", file.read_text(encoding="utf-8"), file.name)

    def test_checksums(self):
        lines = (ROOT / "data" / "contest-dataset.sha256").read_text(encoding="utf-8").splitlines()
        self.assertEqual(len(lines), 17)
        for line in lines:
            self.assertRegex(line, r"^[0-9a-f]{64}  \w+\.csv$")

    def test_own_data_set_hangs_together(self):
        def read(name):
            with open(ROOT / "data" / name, encoding="utf-8", newline="") as file:
                return list(csv.DictReader(file))

        zones = {row["zone"] for row in read("zones.csv")}
        self.assertEqual((len(zones), len(read("care.csv"))), (5, 16))
        for row in read("putaway.csv"):
            self.assertIn(row["bin"].split("-")[0], zones)


if __name__ == "__main__":
    unittest.main()
