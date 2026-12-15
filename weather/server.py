"""Recorded weather for the CrunchCo warehouse, in the shape of the Open-Meteo forecast API.

It stands in for https://api.open-meteo.com so the whole project runs without internet
access and gives the same answer every time.

    GET /v1/forecast?latitude=40.26&longitude=-76.80&hourly=dew_point_2m&issued=2026-12-11
    GET /health

`issued` is the only addition to the real API: the day the forecast was made. A day without a
recording gets the latest one before it, and the answer says which.
Set WEATHER_FAIL=1 to answer 503, to see what the warehouse page does without weather.
"""
import json
import os
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

RECORDED = Path(__file__).with_name("recorded") / "harrisburg-2026-12.json"


def forecast(recorded: dict, query: dict) -> tuple[int, dict]:
    """Return (status, body) for a forecast request."""
    asked = query.get("issued", [max(recorded["issued"])])[0]
    issued = max((day for day in recorded["issued"] if day <= asked), default=None)
    if issued is None:
        return 400, {"error": True, "reason": f"The first recorded forecast is of {min(recorded['issued'])}"}
    block = recorded["issued"][issued]
    wanted = [name for part in query.get("hourly", []) for name in part.split(",") if name]
    unknown = [name for name in wanted if name not in block or name == "time"]
    if unknown:
        return 400, {"error": True, "reason": f"Not recorded: {', '.join(unknown)}"}
    units = recorded["meta"]["hourly_units"]
    return 200, {
        **recorded["meta"],
        "issued": issued,
        "hourly_units": {name: units[name] for name in ["time", *wanted]},
        "hourly": {name: block[name] for name in ["time", *wanted]},
    }


class Handler(BaseHTTPRequestHandler):
    recorded = json.loads(RECORDED.read_text(encoding="utf-8"))

    def do_GET(self):  # noqa: N802 (name fixed by http.server)
        url = urlsplit(self.path)
        if url.path == "/health":
            self.reply(200, {"status": "ok"})
        elif url.path != "/v1/forecast":
            self.reply(404, {"error": True, "reason": "Not Found"})
        elif os.environ.get("WEATHER_FAIL") == "1":
            self.reply(503, {"error": True, "reason": "Weather source switched off (WEATHER_FAIL=1)"})
        else:
            self.reply(*forecast(self.recorded, parse_qs(url.query)))

    def reply(self, status: int, body: dict):
        data = json.dumps(body, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


if __name__ == "__main__":
    ThreadingHTTPServer(("", int(os.environ.get("PORT", "8080"))), Handler).serve_forever()
