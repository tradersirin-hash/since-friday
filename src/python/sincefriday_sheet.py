"""Puts IRIS BI widgets and the handover on paper. Input: plain dictionaries made by SinceFriday.Sheet.

A widget is {"name", "title", "kind", "columns": [label], "decimals": [per column],
"rows": [{"label", "values": [number, text or None]}], "box": [row, column, rows, columns]}.
Kinds: bars, stacked, columns, lines, pie, table.
"""
import math

from sincefriday_pdf import Document, shorten, width, wrap

INK, QUIET, LINE, BAND, ACCENT = "#16211c", "#55635c", "#d9dfdc", "#f5f7f6", "#155e45"
SERIES = ["#257de0", "#f47230", "#00b894", "#f2a600", "#ee7fac", "#008a17", "#6a4ce2", "#ec4647"]
OTHER = "#a9b4ae"
BAD, GOOD = "#c22f30", "#0f7a2a"
MARGIN = 34


def number(value, decimals=None) -> str:
    if value is None or value == "":
        return "-"
    if isinstance(value, str):
        return value
    if decimals is None:
        decimals = 0 if float(value).is_integer() else 1
    return f"{value:,.{decimals}f}"


def amount(value) -> float:
    return value if isinstance(value, (int, float)) else 0


def colour(index: int) -> str:
    return SERIES[index] if index < len(SERIES) else OTHER


def ticks(top: float, wanted: int = 4) -> list:
    """Round steps from zero up to at least the highest value."""
    if top <= 0:
        return [0, 1]
    rough = top / wanted
    power = 10 ** math.floor(math.log10(rough))
    step = next(s * power for s in (1, 2, 2.5, 5, 10) if s * power >= rough - 1e-12)
    return [i * step for i in range(math.ceil(top / step - 1e-9) + 1)]


# ---------------------------------------------------------------- widgets

def note(page, x, y, text) -> None:
    page.text(x, y + 9, text, 8, QUIET)


def legend(page, x, y, w, names) -> float:
    """One entry per series; returns the height it took."""
    if len(names) < 2:
        return 0
    left, top = x, y
    for index, name in enumerate(names):
        text = shorten(name, 7.5, w - 12)
        need = width(text, 7.5) + 20
        if left > x and left + need > x + w + 10:
            left, top = x, top + 11
        page.box(left, top + 1, 7, 7, fill=colour(index))
        page.text(left + 10, top + 7.5, text, 7.5, QUIET)
        left += need
    return top - y + 14


def bars(page, x, y, w, h, widget, stacked) -> None:
    rows, names = widget["rows"], widget["columns"]
    used = legend(page, x, y, w, names)
    y, h = y + used, h - used
    smallest = 8 if stacked else 6 * len(names) + 2
    fits = max(1, int(h / smallest))
    if len(rows) > fits:
        fits = max(1, int((h - 9) / smallest))
        page.text(x + w, y + h, f"{len(rows) - fits} more", 7, QUIET, align="right")
        rows, h = rows[:fits], h - 9
    values = [[amount(cell) for cell in row["values"]] for row in rows]
    top = max((sum(v) if stacked else max(v, default=0) for v in values), default=0) or 1
    labels = min(w * .42, max(width(row["label"], 7.5) for row in rows) + 6)
    if stacked:
        ends = max(width(number(sum(v)), 7) for v in values) + 6
    else:
        ends = max(width(number(c, d), 7) for v in values for c, d in zip(v, widget["decimals"])) + 6
    scale = (w - labels - ends) / top
    slot = min(h / len(rows), 44)
    for i, (row, cells) in enumerate(zip(rows, values)):
        middle = y + slot * (i + .5)
        page.text(x + labels - 6, middle + 2.6, shorten(row["label"], 7.5, labels - 6), 7.5, INK, align="right")
        if stacked:
            tall, left = min(slot * .6, 12), x + labels
            for s, cell in enumerate(cells):
                if cell > 0:
                    page.box(left, middle - tall / 2, max(cell * scale - .8, .4), tall, fill=colour(s))
                    left += cell * scale
            page.text(left + 3, middle + 2.5, number(sum(cells)), 7, QUIET)
        else:
            tall = min(slot * .78 / len(cells), 11)
            for s, cell in enumerate(cells):
                low = middle - tall * len(cells) / 2 + s * tall
                page.box(x + labels, low, max(cell * scale, .4), max(tall - 1, 1), fill=colour(s))
                page.text(x + labels + max(cell * scale, 0) + 3, low + tall / 2 + 1.9,
                          number(row["values"][s], widget["decimals"][s]), min(7, tall + 1), QUIET)
    page.line([(x + labels, y), (x + labels, y + slot * len(rows))], QUIET, .6)


def plot(page, x, y, w, h, widget) -> None:
    """Lines or columns over the rows, with a scale on the left."""
    rows, names = widget["rows"], widget["columns"]
    used = legend(page, x, y, w, names)
    y, h = y + used + 4, h - used - 4
    marks = ticks(max((amount(cell) for row in rows for cell in row["values"]), default=0))
    decimals = 0 if all(float(mark).is_integer() for mark in marks) else 1
    left = max(width(number(mark, decimals), 7) for mark in marks) + 6
    slot = (w - left) / len(rows)
    longest = max(width(row["label"], 7) for row in rows)
    slanted = longest > slot - 3
    foot = min(longest * .72 + 8, h * .35) if slanted else 13
    base = y + h - foot

    def high(value):
        return base - value / marks[-1] * (base - y)

    for mark in marks:
        page.line([(x + left, high(mark)), (x + w, high(mark))], QUIET if mark == 0 else LINE, .5)
        page.text(x + left - 4, high(mark) + 2.4, number(mark, decimals), 7, QUIET, align="right")
    every = max(1, math.ceil(9 / slot))
    for i, row in enumerate(rows):
        centre = x + left + slot * (i + .5)
        if i % every:
            continue
        if slanted:
            page.text(centre + 3, base + 9, shorten(row["label"], 7, foot / .72), 7, QUIET, align="right", angle=45)
        else:
            page.text(centre, base + 10, row["label"], 7, QUIET, align="center")
    if widget["kind"] == "columns":
        wide = min(slot * .7 / len(names), 22)
        for i, row in enumerate(rows):
            start = x + left + slot * (i + .5) - wide * len(names) / 2
            for s, cell in enumerate(row["values"]):
                if amount(cell) > 0:
                    page.box(start + s * wide, high(cell), max(wide - 1, .6), base - high(cell), fill=colour(s))
        return
    for s in range(len(names)):
        runs, run = [], []
        for i, row in enumerate(rows):
            cell = row["values"][s]
            if isinstance(cell, (int, float)):
                run.append((x + left + slot * (i + .5), high(cell)))
            elif run:
                runs.append(run)
                run = []
        for run in runs + ([run] if run else []):
            if len(run) > 1:
                page.line(run, colour(s), 1.5)
            for point in run if len(rows) <= 31 or len(run) == 1 else []:
                page.dot(*point, 2, colour(s))
        last = [(i, row["values"][s]) for i, row in enumerate(rows) if isinstance(row["values"][s], (int, float))]
        if last and len(rows) <= 31:
            i, value = last[-1]
            page.text(x + left + slot * (i + .5) + 5, high(value) + 2.4, number(value, widget["decimals"][s]), 7, INK)


def pie(page, x, y, w, h, widget) -> None:
    """The first measure, as on screen, with the number of every slice next to it."""
    rows = [(row["label"], amount(row["values"][0])) for row in widget["rows"]]
    total = sum(value for _, value in rows)
    if total <= 0:
        return note(page, x, y, "Nothing to show")
    if len(rows) > 8:
        rows = rows[:7] + [("Others", sum(value for _, value in rows[7:]))]
    beside = w > h * 1.5
    radius = min(h / 2, w * .22) if beside else max(min(w / 2, (h - 13 * len(rows) - 8) / 2), 8)
    cx, cy = (x + radius, y + h / 2) if beside else (x + w / 2, y + radius)
    turn = 0
    for index, (_, value) in enumerate(rows):
        page.wedge(cx, cy, radius, turn, turn + value / total, colour(index))
        turn += value / total
    left, top = (x + 2 * radius + 14, y + h / 2 - 6.5 * len(rows)) if beside else (x, y + 2 * radius + 8)
    for index, (label, value) in enumerate(rows):
        line = top + 13 * index + 8
        text = number(value, widget["decimals"][0])
        page.box(left, line - 6, 7, 7, fill=colour(index))
        page.text(x + w, line, f"{100 * value / total:.1f}%", 7.5, QUIET, align="right")
        page.text(x + w - 34, line, text, 7.5, INK, align="right")
        page.text(left + 11, line, shorten(label, 7.5, x + w - 42 - width(text, 7.5) - left - 11), 7.5, INK)


def table(page, x, y, w, h, widget, start=0) -> int:
    """Rows from start on, as many as fit; returns the number of the first row left over."""
    rows, names = widget["rows"], widget["columns"]
    first = min(w * .45, max(width(row["label"], 7.5) for row in rows) + 12)
    slot = min((w - first) / len(names), 130)
    heads = [wrap(name, 7, slot - 6, True) for name in names]
    tall = 9 * max(len(text) for text in heads) + 5
    page.box(x, y, first + slot * len(names), tall, fill=BAND)
    for c, head in enumerate(heads):
        for i, text in enumerate(head):
            page.text(x + first + slot * (c + 1) - 4, y + 9 + 9 * i, text, 7, QUIET, True, "right")
    line = y + tall
    for index in range(start, len(rows)):
        if line + 12.5 > y + h and index > start:
            return index
        page.text(x + 4, line + 9, shorten(rows[index]["label"], 7.5, first - 8), 7.5)
        for c, cell in enumerate(rows[index]["values"]):
            text = shorten(number(cell, widget["decimals"][c]), 7.5, slot - 4)
            page.text(x + first + slot * (c + 1) - 4, line + 9, text, 7.5, align="right")
        line += 12.5
        page.line([(x, line), (x + first + slot * len(names), line)], LINE, .4)
    return len(rows)


def draw(page, x, y, w, h, widget) -> None:
    """One widget with its title, in a box."""
    page.box(x, y, w, h, line=LINE)
    x, y, w, h = x + 9, y + 8, w - 18, h - 16
    for text in wrap(widget["title"], 9, w, True)[:2]:
        page.text(x, y + 8, text, 9, INK, True)
        y, h = y + 12, h - 12
    y, h = y + 4, h - 4
    if widget.get("error"):
        return note(page, x, y, shorten(widget["error"], 8, w))
    if not widget["rows"] or not widget["columns"]:
        return note(page, x, y, "No data")
    kind = widget["kind"]
    if kind in ("bars", "stacked"):
        bars(page, x, y, w, h, widget, kind == "stacked")
    elif kind in ("lines", "columns"):
        plot(page, x, y, w, h, widget)
    elif kind == "pie":
        pie(page, x, y, w, h, widget)
    else:
        done = table(page, x, y, w, h - 8, widget)
        if done < len(widget["rows"]):
            page.text(x + w, y + h, f"{len(widget['rows']) - done} more rows", 7, QUIET, align="right")


# ---------------------------------------------------------------- dashboards on sheets

def head(page, title, right) -> float:
    room = page.width - 2 * MARGIN - width(right, 8) - 14
    page.text(MARGIN, MARGIN + 11, shorten(title, 15, room, True), 15, INK, True)
    page.text(page.width - MARGIN, MARGIN + 11, right, 8, QUIET, align="right")
    page.line([(MARGIN, MARGIN + 19), (page.width - MARGIN, MARGIN + 19)], ACCENT, 1.2)
    return MARGIN + 28


def number_pages(document, left) -> None:
    for index, page in enumerate(document.pages, 1):
        page.text(MARGIN, page.height - 18, left, 7, QUIET)
        page.text(page.width - MARGIN, page.height - 18, f"{index} / {len(document.pages)}", 7, QUIET, align="right")


def as_on_screen(page, top, widgets) -> None:
    """Every widget at the place it has on the dashboard."""
    down = max(w["box"][0] + w["box"][2] for w in widgets)
    across = max(w["box"][1] + w["box"][3] for w in widgets)
    wide, tall = (page.width - 2 * MARGIN) / across, (page.height - top - 30) / down
    for widget in widgets:
        row, column, rows, columns = widget["box"]
        draw(page, MARGIN + column * wide + 3, top + row * tall + 3, columns * wide - 6, rows * tall - 6, widget)


def in_a_grid(page, top, widgets) -> None:
    """One big, two next to each other, then two, three or four per row."""
    count = len(widgets)
    across = 1 if count == 1 else 2 if count <= 4 else 3 if count <= 9 else 4
    if page.height > page.width:
        across = 1 if count <= 3 else 2 if count <= 8 else 3
    down = math.ceil(count / across)
    wide, tall = (page.width - 2 * MARGIN) / across, (page.height - top - 30) / down
    for index, widget in enumerate(widgets):
        draw(page, MARGIN + index % across * wide + 3, top + index // across * tall + 3, wide - 6, tall - 6, widget)


def with_numbers(document, title, right, widget) -> None:
    """One widget on its own sheet: the chart and every number under it, on more sheets if it needs them."""
    page = document.page()
    top, bottom = head(page, title, right), page.height - 30
    empty = widget.get("error") or not widget["rows"] or not widget["columns"]
    if widget["kind"] != "table" or empty:
        tall = 60 if empty else min(340, (bottom - top) * .58)
        draw(page, MARGIN, top, page.width - 2 * MARGIN, tall, widget)
        top += tall + 12
    else:
        page.text(MARGIN, top + 8, widget["title"], 11, INK, True)
        top += 18
    start = 0
    while not empty:
        start = table(page, MARGIN, top, page.width - 2 * MARGIN, bottom - top, widget, start)
        if start >= len(widget["rows"]):
            return
        page = document.page()
        top = head(page, title, right)


def dashboards(request: dict) -> bytes:
    """request: {"title", "asOf", "printed", "paper", "orientation", "layout", "sheets",
    "dashboards": [{"title", "widgets"}]}

    layout "screen": one sheet per dashboard, arranged as on screen.
    layout "pages":  one sheet per widget, with all its numbers.
    sheets [["Suppliers", "Week"], ["Stock"]]: the widgets you name, on the sheets you want."""
    document = Document(request["title"], request["paper"], request["orientation"] == "landscape")
    right = request["asOf"]
    for board in request["dashboards"]:
        widgets = [widget for widget in board["widgets"] if widget["kind"] != "empty"]
        if request.get("sheets"):
            by_name = {widget["name"].lower(): widget for widget in widgets}
            for names in request["sheets"]:
                sheet = [by_name[name.strip().lower()] for name in names if name.strip().lower() in by_name]
                if sheet:
                    page = document.page()
                    in_a_grid(page, head(page, board["title"], right), sheet)
        elif request["layout"] == "pages":
            for widget in widgets:
                with_numbers(document, board["title"], right, widget)
        elif widgets:
            page = document.page()
            as_on_screen(page, head(page, board["title"], right), widgets)
    if not document.pages:
        page = document.page()
        note(page, MARGIN, head(page, request["title"], right), "There is nothing to print: no widget of this name.")
    number_pages(document, request["printed"])
    return document.to_bytes()


# ---------------------------------------------------------------- the handover on paper

GROUPS = [("new", "New"), ("worse", "Got worse"), ("open", "Still open"), ("cleared", "Cleared by itself"), ("done", "Done")]


def handover(request: dict) -> bytes:
    """request: {"title", "headline", "asOf", "printed", "paper", "tiles": [{"name", "value", "was", "mood"}],
    "groups": {"new": [{"title", "detail", "todo", "why"}]}, "dashboards": [...]}

    Portrait. An open problem has a box to tick; a closed one needs no work, so it gets one short line.
    The dashboard follows on its own sheet."""
    document = Document(request["title"], request["paper"])
    page = document.page()
    wide, bottom = page.width - 2 * MARGIN, page.height - 34
    top = head(page, request["title"], request["asOf"]) + 6
    for text in wrap(request["headline"], 12, wide, True):
        page.text(MARGIN, top + 10, text, 12, INK, True)
        top += 16
    top += 6
    slot = wide / len(request["tiles"])
    for index, tile in enumerate(request["tiles"]):
        left = MARGIN + index * slot
        for i, text in enumerate(wrap(tile["name"], 7.5, slot - 10)[:2]):
            page.text(left, top + 8 + 9 * i, text, 7.5, QUIET)
        page.text(left, top + 35, tile["value"], 16, INK, True)
        for i, text in enumerate(wrap(tile["was"], 7.5, slot - 10)[:2]):
            page.text(left, top + 47 + 9 * i, text, 7.5, {"bad": BAD, "good": GOOD}.get(tile["mood"], QUIET))
    top += 66

    for key, title in GROUPS:
        lines = request["groups"].get(key) or []
        if not lines:
            continue
        closed = key in ("cleared", "done")
        if top + 70 > bottom:
            page = document.page()
            top = head(page, request["title"], request["asOf"])
        page.text(MARGIN, top + 12, f"{title} ({len(lines)})", 11, ACCENT, True)
        top += 18
        for line in lines:
            if closed:
                name = wrap(line["title"], 8.5, wide * .48 - 18)
                why = wrap(line.get("why") or line["detail"], 8.5, wide * .5)
                tall = 11 * max(len(name), len(why)) + 5
            else:
                name = wrap(line["title"], 9.5, wide * .62, True)
                detail = wrap(line["detail"], 8.5, wide * .62)
                why = wrap(line.get("why") or "", 8.5, wide * .62)
                todo = wrap(line["todo"], 8.5, wide * .3, True)
                tall = max(12 * len(name) + 11 * len(detail + why), 11 * len(todo)) + 7
            if top + tall > bottom:
                page = document.page()
                top = head(page, request["title"], request["asOf"])
            page.line([(MARGIN, top), (page.width - MARGIN, top)], LINE, .5)
            if closed:
                for left, texts, ink in ((18, name, INK), (wide * .5, why, QUIET)):
                    for i, text in enumerate(texts):
                        page.text(MARGIN + left, top + 11 + 11 * i, text, 8.5, ink)
                top += tall
                continue
            page.box(MARGIN + 1, top + 5, 9, 9, line=INK, thickness=.8)
            for i, text in enumerate(todo):
                page.text(MARGIN + wide * .68, top + 13 + 11 * i, text, 8.5, INK, True)
            base = top + 13
            for text in name:
                page.text(MARGIN + 18, base, text, 9.5, INK, True)
                base += 12
            for text, ink in [(text, QUIET) for text in detail] + [(text, INK) for text in why]:
                page.text(MARGIN + 18, base - 1, text, 8.5, ink)
                base += 11
            top += tall
        top += 8

    charts = Document(request["title"], request["paper"], True)
    for board in request["dashboards"]:
        page = charts.page()
        as_on_screen(page, head(page, board["title"], request["asOf"]), board["widgets"])
    document.pages += charts.pages
    number_pages(document, request["printed"])
    return document.to_bytes()
