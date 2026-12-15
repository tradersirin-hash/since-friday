"""Healthy means: the page can be used. `docker compose up --wait` returns at that moment."""
import json
import sys
import urllib.request

try:
    with urllib.request.urlopen("http://127.0.0.1:52773/sincefriday/api/v1/health", timeout=4) as answer:
        health = json.load(answer)
except Exception as error:  # any failure means: not ready yet
    sys.exit(f"not ready: {error}")
sys.exit(0 if health["status"] == "ok" else f"not ready: {health['status']}")
