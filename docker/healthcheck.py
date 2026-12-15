"""Healthy means: the page can be used. `docker compose up --wait` returns at that moment."""
import json
import sys
import urllib.error
import urllib.request
from pathlib import Path

try:
    with urllib.request.urlopen("http://127.0.0.1:52773/sincefriday/api/v1/health", timeout=4) as answer:
        status = json.load(answer)["status"]
except urllib.error.HTTPError as error:
    # With SF_LOGIN=1 nobody gets an answer without a password; docker/start.sh leaves a file when it is done.
    status = "ok" if error.code == 401 and Path("/tmp/since-friday-started").exists() else str(error)
except Exception as error:  # any other failure means: not ready yet
    status = str(error)
sys.exit(0 if status == "ok" else f"not ready: {status}")
