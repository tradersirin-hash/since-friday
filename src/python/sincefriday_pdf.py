"""A small PDF writer: text in Helvetica, lines, boxes, circles and wedges. No packages needed, so it
runs inside IRIS as it is. Coordinates are points from the top left corner of the page."""
import math
import unicodedata
import zlib

PAPER = {"a4": (595.28, 841.89), "letter": (612, 792), "a3": (841.89, 1190.55)}

# Glyph widths of the two built-in fonts, characters 32 to 126, in thousandths of the font size.
_REGULAR = [278, 278, 355, 556, 556, 889, 667, 191, 333, 333, 389, 584, 278, 333, 278, 278, 556, 556, 556, 556, 556,
            556, 556, 556, 556, 556, 278, 278, 584, 584, 584, 556, 1015, 667, 667, 722, 722, 667, 611, 778, 722, 278,
            500, 667, 556, 833, 722, 778, 667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 278, 278, 278, 469,
            556, 333, 556, 556, 500, 556, 556, 278, 556, 556, 222, 222, 500, 222, 833, 556, 556, 556, 556, 333, 500,
            278, 556, 500, 722, 500, 500, 500, 334, 260, 334, 584]
_BOLD = [278, 333, 474, 556, 556, 889, 722, 238, 333, 333, 389, 584, 278, 333, 278, 278, 556, 556, 556, 556, 556,
         556, 556, 556, 556, 556, 333, 333, 584, 584, 584, 611, 975, 722, 722, 722, 722, 667, 611, 778, 722, 278,
         556, 722, 611, 833, 722, 778, 667, 778, 722, 667, 611, 722, 667, 944, 667, 667, 611, 333, 278, 333, 584,
         556, 333, 556, 611, 556, 611, 556, 333, 611, 611, 278, 278, 556, 278, 889, 611, 611, 611, 611, 389, 556,
         333, 611, 556, 778, 556, 556, 500, 389, 280, 389, 584]
_OTHER = {"–": 556, "—": 1000, "•": 350, "·": 278, "…": 1000, "×": 584, "°": 400,
          "‘": 222, "’": 222, "“": 333, "”": 333, "€": 556, "£": 556, " ": 278}


def clean(text) -> str:
    """Only characters the built-in fonts have. Others lose their accent or become a question mark."""
    result = []
    for char in " ".join(str(text).split()):
        try:
            char.encode("cp1252")
        except UnicodeEncodeError:
            char = "i" if char == "ı" else unicodedata.normalize("NFKD", char)[0]
            try:
                char.encode("cp1252")
            except UnicodeEncodeError:
                char = "?"
        result.append(char)
    return "".join(result)


def width(text, size: float, bold: bool = False) -> float:
    table, total = (_BOLD if bold else _REGULAR), 0
    for char in clean(text):
        if " " <= char <= "~":
            total += table[ord(char) - 32]
        elif char in _OTHER:
            total += _OTHER[char]
        else:
            base = unicodedata.normalize("NFKD", char)[0]
            total += table[ord(base) - 32] if " " <= base <= "~" else 600
    return total * size / 1000


def shorten(text, size: float, limit: float, bold: bool = False) -> str:
    """Cut the text so that it fits, with three dots at the end."""
    text = clean(text)
    if width(text, size, bold) <= limit:
        return text
    while text and width(text.rstrip() + "…", size, bold) > limit:
        text = text[:-1]
    return text.rstrip() + "…" if text else ""


def wrap(text, size: float, limit: float, bold: bool = False) -> list:
    """Break the text into lines at its spaces."""
    lines, line = [], ""
    for word in clean(text).split():
        longer = f"{line} {word}" if line else word
        if line and width(longer, size, bold) > limit:
            lines.append(line)
            line = word
        else:
            line = longer
    return [shorten(row, size, limit, bold) for row in lines + ([line] if line else [])]


def _rgb(colour: str) -> str:
    return " ".join(f"{int(colour[i:i + 2], 16) / 255:.3f}" for i in (1, 3, 5))


class Page:
    def __init__(self, size):
        self.width, self.height = size
        self.parts = []

    def _y(self, y: float) -> float:
        return self.height - y

    def text(self, x, y, text, size=9, colour="#16211c", bold=False, align="left", angle=0) -> None:
        """Write one line; y is the base line."""
        text = clean(text)
        if not text:
            return
        shift = {"left": 0, "right": 1, "center": .5}[align] * width(text, size, bold)
        turn = math.radians(angle)
        cos, sin = math.cos(turn), math.sin(turn)
        x, y = x - shift * cos, self._y(y) - shift * sin
        escaped = text.replace("\\", "\\\\").replace("(", "\\(").replace(")", "\\)")
        self.parts.append(f"BT /{'F2' if bold else 'F1'} {size:.2f} Tf {_rgb(colour)} rg "
                          f"{cos:.4f} {sin:.4f} {-sin:.4f} {cos:.4f} {x:.2f} {y:.2f} Tm ({escaped}) Tj ET")

    def box(self, x, y, w, h, fill=None, line=None, thickness=.6) -> None:
        colours = (f"{_rgb(fill)} rg " if fill else "") + (f"{_rgb(line)} RG {thickness} w " if line else "")
        paint = "B" if fill and line else "f" if fill else "S"
        self.parts.append(f"{colours}{x:.2f} {self._y(y + h):.2f} {w:.2f} {h:.2f} re {paint}")

    def line(self, points, colour="#d9dfdc", thickness=.6) -> None:
        path = " ".join(f"{x:.2f} {self._y(y):.2f} {'l' if i else 'm'}" for i, (x, y) in enumerate(points))
        self.parts.append(f"{_rgb(colour)} RG {thickness} w 1 J 1 j {path} S")

    def wedge(self, x, y, radius, start, end, colour, gap="#ffffff") -> None:
        """A slice of a pie. Angles in turns, clockwise from twelve o'clock."""
        steps = max(1, math.ceil((end - start) * 8))
        part = (end - start) / steps * 2 * math.pi
        reach = 4 / 3 * math.tan(part / 4) * radius
        middle = self._y(y)
        angle = start * 2 * math.pi
        px, py = x + radius * math.sin(angle), middle + radius * math.cos(angle)
        whole = end - start > .9999
        path = [f"{px:.2f} {py:.2f} m" if whole else f"{x:.2f} {middle:.2f} m {px:.2f} {py:.2f} l"]
        for _ in range(steps):
            after = angle + part
            qx, qy = x + radius * math.sin(after), middle + radius * math.cos(after)
            path.append(f"{px + reach * math.cos(angle):.2f} {py - reach * math.sin(angle):.2f} "
                        f"{qx - reach * math.cos(after):.2f} {qy + reach * math.sin(after):.2f} {qx:.2f} {qy:.2f} c")
            angle, px, py = after, qx, qy
        self.parts.append(f"{_rgb(colour)} rg {_rgb(gap)} RG 1.2 w {' '.join(path)} h {'f' if whole else 'B'}")

    def dot(self, x, y, radius, colour, ring="#ffffff") -> None:
        self.wedge(x, y, radius + 1, 0, 1, ring)
        self.wedge(x, y, radius, 0, 1, colour)


class Document:
    def __init__(self, title: str, paper: str = "a4", landscape: bool = False):
        size = PAPER[paper.lower()]
        self.size = (size[1], size[0]) if landscape else size
        self.title = title
        self.pages = []

    def page(self) -> Page:
        self.pages.append(Page(self.size))
        return self.pages[-1]

    def to_bytes(self) -> bytes:
        objects = []

        def add(body: bytes) -> int:
            objects.append(body)
            return len(objects)

        fonts = [add(f"<< /Type /Font /Subtype /Type1 /BaseFont /{name} /Encoding /WinAnsiEncoding >>".encode())
                 for name in ("Helvetica", "Helvetica-Bold")]
        tree = len(objects) + 2 * len(self.pages) + 1
        kids = []
        for page in self.pages:
            stream = zlib.compress("\n".join(page.parts).encode("cp1252"), 9)
            content = add(f"<< /Length {len(stream)} /Filter /FlateDecode >>\nstream\n".encode() + stream + b"\nendstream")
            kids.append(add(f"<< /Type /Page /Parent {tree} 0 R /MediaBox [0 0 {page.width:.2f} {page.height:.2f}] "
                            f"/Resources << /Font << /F1 {fonts[0]} 0 R /F2 {fonts[1]} 0 R >> >> /Contents {content} 0 R >>".encode()))
        add(f"<< /Type /Pages /Count {len(kids)} /Kids [{' '.join(f'{kid} 0 R' for kid in kids)}] >>".encode())
        root = add(f"<< /Type /Catalog /Pages {tree} 0 R /Lang (en) /ViewerPreferences << /DisplayDocTitle true >> >>".encode())
        info = add(b"<< /Title <" + ("﻿" + self.title).encode("utf-16-be").hex().encode() + b"> /Creator (Since Friday) >>")

        out = bytearray(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
        offsets = []
        for number, body in enumerate(objects, 1):
            offsets.append(len(out))
            out += f"{number} 0 obj\n".encode() + body + b"\nendobj\n"
        start = len(out)
        out += f"xref\n0 {len(objects) + 1}\n0000000000 65535 f \n".encode()
        out += b"".join(f"{offset:010d} 00000 n \n".encode() for offset in offsets)
        out += f"trailer\n<< /Size {len(objects) + 1} /Root {root} 0 R /Info {info} 0 R >>\nstartxref\n{start}\n%%EOF\n".encode()
        return bytes(out)
