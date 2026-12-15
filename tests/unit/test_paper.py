import re
import sys
import unittest
import zlib
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "src" / "python"))

import sincefriday_sheet as sheet  # noqa: E402
from sincefriday_pdf import Document, clean, shorten, width, wrap  # noqa: E402


def widget(kind="bars", rows=3, columns=2, name="W", **more):
    return {"name": name, "title": f"A {kind} widget", "kind": kind, "box": [0, 0, 5, 6], "columns": [f"Column {c}" for c in range(columns)],
            "decimals": [0] * columns, "rows": [{"label": f"Row {r}", "values": [10 * r + c for c in range(columns)]} for r in range(rows)], **more}


def request(*widgets, **more):
    return {"title": "Test", "asOf": "today", "printed": "now", "paper": "a4", "orientation": "landscape", "layout": "screen",
            "dashboards": [{"title": "Board", "widgets": list(widgets)}], **more}


def texts(pdf):
    """The text on every page, and a check that the file is put together correctly."""
    start = int(re.search(rb"startxref\n(\d+)\n%%EOF\n$", pdf).group(1))
    assert pdf[start:start + 5] == b"xref\n"
    for number, offset in enumerate(re.findall(rb"(\d{10}) 00000 n ", pdf[start:]), 1):
        assert pdf[int(offset):].startswith(b"%d 0 obj\n" % number), number
    pages = [zlib.decompress(match) for match in re.findall(rb"/FlateDecode >>\nstream\n(.*?)\nendstream", pdf, re.S)]
    assert all(b"nan" not in page and b"inf" not in page for page in pages)
    return [[text.decode("cp1252") for text in re.findall(rb"\(((?:\\.|[^\\)])*)\) Tj", page)] for page in pages]


class Writer(unittest.TestCase):
    def test_width_of_known_text(self):
        self.assertAlmostEqual(width("Hello", 10), 22.78)  # 722 + 556 + 222 + 222 + 556
        self.assertGreater(width("Hello", 10, True), width("Hello", 10))

    def test_letters_the_fonts_do_not_have(self):
        self.assertEqual(clean("Uğur İış 中 café\n€"), "Ugur Iis ? café €")

    def test_text_never_gets_wider_than_its_place(self):
        for limit in (3, 20, 60):
            self.assertLessEqual(width(shorten("Winter Wonderland Grand Basket", 9, limit), 9), limit)
            for line in wrap("Winter Wonderland Grand Basket", 9, limit):
                self.assertLessEqual(width(line, 9), limit)

    def test_brackets_and_backslashes(self):
        document = Document("Test")
        document.page().text(10, 10, "a (b) \\ c")
        self.assertEqual(texts(document.to_bytes()), [["a \\(b\\) \\\\ c"]])


class Dashboards(unittest.TestCase):
    def test_every_kind_with_odd_data(self):
        for kind in ("bars", "stacked", "columns", "lines", "pie", "table"):
            for rows, columns in ((1, 1), (3, 2), (40, 1), (120, 3), (2, 9)):
                with self.subTest(kind=kind, rows=rows, columns=columns):
                    one = widget(kind, rows, columns)
                    one["rows"][0]["values"][0] = None
                    for layout in ("screen", "pages"):
                        texts(sheet.dashboards(request(one, layout=layout)))

    def test_nothing_but_zeros_and_no_rows(self):
        for kind in ("bars", "stacked", "columns", "lines", "pie", "table"):
            flat = widget(kind)
            for row in flat["rows"]:
                row["values"] = [0, None]
            texts(sheet.dashboards(request(flat)))
            self.assertIn("No data", texts(sheet.dashboards(request(widget(kind, rows=0))))[0])

    def test_one_sheet_per_widget_shows_every_row(self):
        pages = texts(sheet.dashboards(request(widget("bars", 150), layout="pages")))
        shown = [text for page in pages for text in page]
        self.assertGreater(len(pages), 1)
        for row in range(150):
            self.assertIn(f"Row {row}", shown)
        self.assertIn(f"{len(pages)} / {len(pages)}", pages[-1])

    def test_my_own_sheets(self):
        widgets = [widget(name=name, kind="table") for name in ("One", "Two", "Three")]
        for one in widgets:
            one["title"] = one["name"]
        pages = texts(sheet.dashboards(request(*widgets, sheets=[["two", " One "], ["Three", "Unknown"], ["Unknown"]])))
        self.assertEqual([[name for name in ("One", "Two", "Three") if name in page] for page in pages], [["One", "Two"], ["Three"]])

    def test_a_widget_that_failed_says_why(self):
        self.assertIn("No such cube", texts(sheet.dashboards(request(widget(error="No such cube"))))[0])

    def test_ticks_are_round_and_reach_the_top(self):
        for top in (.3, 1, 7, 97.4, 100, 101, 4890, 79641.15):
            marks = sheet.ticks(top)
            self.assertGreaterEqual(marks[-1], top * .999999)
            self.assertLessEqual(len(marks), 7)


class Handover(unittest.TestCase):
    def test_long_lists_go_on_more_pages(self):
        line = {"title": "Truck is missing", "detail": "Somewhere", "why": "", "todo": "Call the carrier"}
        tile = {"name": "Late", "value": "141", "was": "93 on Friday", "mood": "bad"}
        pages = texts(sheet.handover({**request(widget()), "headline": "Since Friday: 60 new problems.", "tiles": [tile], "groups": {"new": [line] * 60, "done": [line]}}))
        self.assertEqual(sum(page.count("Truck is missing") for page in pages), 61)
        self.assertEqual(sum(page.count("Call the carrier") for page in pages), 60)
        self.assertIn("A bars widget", pages[-1])

    def test_a_weekend_fits_on_one_sheet(self):
        line = {"title": "1,804 x Roasted Cinnamon Almonds (8 oz): too old to ship", "detail": "Bin B-15, expires 3 Jan, 20 days left", "why": "55 orders could still use it on Friday. Now they need a fresh lot.", "todo": "Move it out of the pick area"}
        gone = {"title": "Truck with 440 x Candy Canes (12 ct) is missing", "detail": "Cocoa Ridge Chocolatiers, due Tue 8 Dec", "why": "Still on the road, but no order due soon waits for it any more.", "todo": "Call the carrier"}
        tile = {"name": "Late", "value": "141", "was": "93 on Friday", "mood": "bad"}
        pages = texts(sheet.handover({**request(widget()), "headline": "Since Friday: 1 new problem, 3 got worse, 9 cleared.", "tiles": [tile], "groups": {"new": [line], "worse": [line] * 3, "open": [line] * 4, "cleared": [gone] * 9}}))
        self.assertEqual(len(pages), 2)
        self.assertEqual(sum("Candy Canes" in text for text in pages[0]), 9)
        self.assertNotIn("Call the carrier", pages[0])


if __name__ == "__main__":
    unittest.main()
