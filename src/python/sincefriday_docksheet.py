"""Reads the dock sheet, a CSV with one row per part on a truck. Runs inside IRIS and in plain Python."""
import csv
import io

COLUMNS = ("truck", "arrived", "part", "received", "expires")


def read_sheet(text: str) -> dict:
    """Return {"error": "", "trucks": [...]}, trucks in the order of the sheet.

    Accepts what people's spreadsheets really write: a byte order mark, semicolons, extra spaces
    and upper-case headers.
    """
    try:
        return _read(text)
    except csv.Error as problem:
        return {"error": f"This is not a CSV file: {problem}", "trucks": []}


def _read(text: str) -> dict:
    text = text.lstrip("﻿").lstrip("ï»¿")
    header = text.split("\n", 1)[0]
    delimiter = ";" if header.count(";") > header.count(",") else ","
    reader = csv.reader(io.StringIO(text), delimiter=delimiter)
    names = [cell.strip().lower() for cell in next(reader, [])]
    missing = [name for name in COLUMNS if name not in names]
    if missing:
        return {"error": f"The dock sheet has no column {', '.join(missing)}", "trucks": []}
    trucks = {}
    for cells in reader:
        row = {name: cell.strip() for name, cell in zip(names, cells)}
        if not row.get("truck"):
            continue
        truck = trucks.setdefault(row["truck"], {"uid": row["truck"], "arrived": row.get("arrived", ""), "lines": []})
        received = row.get("received", "")
        truck["lines"].append({
            "part": row.get("part", ""),
            "received": int(received) if received.isdecimal() else received,
            "expires": row.get("expires", ""),
        })
    return {"error": "", "trucks": list(trucks.values())}
