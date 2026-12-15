import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / "src" / "python"), str(ROOT / "weather")]

import server  # noqa: E402
from sincefriday_damp import damp_spells, indoor_humidity, saturation_pressure  # noqa: E402


class Psychrometrics(unittest.TestCase):
    def test_saturation_pressure_matches_published_values(self):
        # Steam-table values; the Magnus formula is an approximation good to about 0.3 %.
        for celsius, hpa in ((0, 6.11), (10, 12.27), (20, 23.37), (30, 42.43)):
            self.assertAlmostEqual(saturation_pressure(celsius) / hpa, 1, delta=0.003)

    def test_air_at_its_dew_point_is_saturated(self):
        self.assertEqual(indoor_humidity(13, 13), 100)

    def test_cold_saturated_air_is_dry_indoors(self):
        self.assertLess(indoor_humidity(0, 15), 37)

    def test_never_above_100(self):
        self.assertEqual(indoor_humidity(18, 13), 100)


class Spells(unittest.TestCase):
    def spells(self, values, **options):
        return damp_spells(list(range(len(values))), values, 65, **options)

    def test_short_dip_stays_one_spell(self):
        self.assertEqual([s["hours"] for s in self.spells([70, 70, 60, 60, 70, 70])], [6])

    def test_long_dip_splits(self):
        self.assertEqual(len(self.spells([70] * 3 + [60] * 3 + [70] * 3)), 2)

    def test_short_spell_is_dropped(self):
        self.assertEqual(self.spells([70, 70, 50, 50, 50]), [])

    def test_threshold_is_inclusive_and_missing_hours_are_not_damp(self):
        self.assertEqual([s["hours"] for s in self.spells([65, 65, 65, None, None, None])], [3])

    def test_peak(self):
        spell = self.spells([66, 80, 71])[0]
        self.assertEqual((spell["peak"], spell["peak_at"]), (80, 1))


class RecordedForecast(unittest.TestCase):
    recorded = json.loads(server.RECORDED.read_text(encoding="utf-8"))

    def test_friday_forecast_already_shows_monday_damp(self):
        status, body = server.forecast(self.recorded, {"issued": ["2026-12-11"], "hourly": ["dew_point_2m"]})
        self.assertEqual(status, 200)
        hourly = body["hourly"]
        indoor = [indoor_humidity(value, 13) for value in hourly["dew_point_2m"]]
        upcoming = [s for s in damp_spells(hourly["time"], indoor, 65) if s["start"] >= "2026-12-11"]
        self.assertEqual(len(upcoming), 1)
        self.assertTrue(upcoming[0]["start"].startswith("2026-12-14"))

    def test_unknown_day_and_unknown_variable_are_refused(self):
        self.assertEqual(server.forecast(self.recorded, {"issued": ["2026-01-01"]})[0], 400)
        self.assertEqual(server.forecast(self.recorded, {"hourly": ["wind"]})[0], 400)

    def test_every_hour_has_a_value(self):
        for block in self.recorded["issued"].values():
            lengths = {len(values) for values in block.values()}
            self.assertEqual(len(lengths), 1)
            self.assertNotIn(None, [value for values in block.values() for value in values])


if __name__ == "__main__":
    unittest.main()
