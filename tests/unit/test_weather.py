import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "weather"))

from server import RECORDED, forecast  # noqa: E402


class Recorded(unittest.TestCase):
    recorded = json.loads(RECORDED.read_text(encoding="utf-8"))

    def ask(self, **query):
        return forecast(self.recorded, {name: [value] for name, value in query.items()})

    def test_each_day_gets_the_latest_recording_before_it(self):
        for asked, issued in (("2026-12-11", "2026-12-11"), ("2026-12-12", "2026-12-11"), ("2026-12-14", "2026-12-14"), ("2026-12-22", "2026-12-14")):
            status, body = self.ask(issued=asked, hourly="dew_point_2m")
            self.assertEqual((status, body["issued"]), (200, issued))
            self.assertEqual(len(body["hourly"]["time"]), len(body["hourly"]["dew_point_2m"]))

    def test_a_day_before_the_first_recording(self):
        self.assertEqual(self.ask(issued="2026-12-10")[0], 400)

    def test_a_value_that_was_not_recorded(self):
        self.assertEqual(self.ask(hourly="snowfall")[0], 400)


if __name__ == "__main__":
    unittest.main()
