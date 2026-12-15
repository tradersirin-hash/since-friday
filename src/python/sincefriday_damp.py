"""Damp-air calculations for the warehouse. Runs inside IRIS (Embedded Python) and in plain Python.

Cold outdoor air holds little water. Once it is warmed indoors its relative humidity falls,
so outdoor relative humidity says little about the stock. The dew point does not change when
air is warmed, which makes it the right input: indoor relative humidity is the vapour pressure
at the outdoor dew point divided by the saturation pressure at the indoor temperature.
"""
import math


def saturation_pressure(celsius: float) -> float:
    """Saturation vapour pressure over water in hPa (Magnus formula, WMO No. 8 coefficients)."""
    return 6.112 * math.exp(17.62 * celsius / (243.12 + celsius))


def indoor_humidity(dew_point: float, indoor_temperature: float) -> float:
    """Relative humidity (%) of outdoor air after it reaches the indoor temperature, at most 100."""
    ratio = saturation_pressure(dew_point) / saturation_pressure(indoor_temperature)
    return min(100.0, 100.0 * ratio)


def damp_spells(times, humidity, threshold: float, min_hours: int = 3, max_gap: int = 2):
    """Group hourly values at or above the threshold into spells.

    Spells separated by at most `max_gap` hours below the threshold are one spell, so a short
    dip does not raise a second alert. Spells shorter than `min_hours` are dropped.
    A missing value (None) counts as below the threshold.
    Returns a list of dicts: start, end (last damp hour), hours, peak, peak_at.
    """
    spells = []
    current = None
    for index, (time, value) in enumerate(zip(times, humidity)):
        if value is None or value < threshold:
            continue
        if current is None or index - current["last"] > max_gap + 1:
            current = {"first": index, "last": index, "peak": value, "peak_at": time}
            spells.append(current)
        current["last"] = index
        if value > current["peak"]:
            current["peak"], current["peak_at"] = value, time
    return [
        {
            "start": times[s["first"]],
            "end": times[s["last"]],
            "hours": s["last"] - s["first"] + 1,
            "peak": round(s["peak"], 1),
            "peak_at": s["peak_at"],
        }
        for s in spells
        if s["last"] - s["first"] + 1 >= min_hours
    ]
