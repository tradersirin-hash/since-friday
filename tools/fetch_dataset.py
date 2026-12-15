"""Fetch the contest data set from the official template, at one fixed commit.

    python tools/fetch_dataset.py target-folder [checksum-file]

Every file is compared with its SHA-256 in data/contest-dataset.sha256. Files that are already in the
target folder and have the right checksum are not fetched again, so the build also works without
internet access after you put the 17 CSV files there.
"""
import hashlib
import sys
import time
import urllib.request
from pathlib import Path

COMMIT = "90f15b90705043aab2cd79092db925acc3604a62"
BASE = f"https://raw.githubusercontent.com/isc-chlangle/sc-developer-contest-setup/{COMMIT}/dataset/"


def fetch(name: str) -> bytes:
    for attempt in range(1, 5):
        try:
            with urllib.request.urlopen(BASE + name, timeout=60) as answer:
                return answer.read()
        except OSError as error:
            if attempt == 4:
                raise SystemExit(f"Could not fetch {BASE + name}: {error}")
            print(f"  {name}: {error}, trying again", flush=True)
            time.sleep(3 * attempt)
    raise AssertionError


def main(target: str, checksums: str) -> None:
    folder = Path(target)
    folder.mkdir(parents=True, exist_ok=True)
    for line in Path(checksums).read_text(encoding="utf-8").splitlines():
        expected, name = line.split()
        file = folder / name
        if file.exists() and hashlib.sha256(file.read_bytes()).hexdigest() == expected:
            print(f"  have  {name}")
            continue
        data = fetch(name)
        if hashlib.sha256(data).hexdigest() != expected:
            raise SystemExit(f"{name} is not the file we know: its SHA-256 differs from {checksums}")
        file.write_bytes(data)
        print(f"  ok    {name} ({len(data):,} bytes)", flush=True)


if __name__ == "__main__":
    default = Path(__file__).resolve().parents[1] / "data" / "contest-dataset.sha256"
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else str(default))
