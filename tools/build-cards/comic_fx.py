"""Bildaufbereitung fuer die Karten-Illustrationen.

Die Originale in art/ bleiben unveraendert. Der Builder nutzt beim Einbetten:

fit_panel()  immer: Motive, die als Panel auf leerem Rand liegen, ausschneiden und
             aufs Kartenformat bringen.
comicify()   nur mit `build.py --comic-fx`: fuer Bilder ohne Comic-Look.

1. Farben auf die Kartenpalette ziehen (Papier, Tusche, Stempelrot, Akzent)
   -> flache Flaechen statt KI-Farbrauschen
2. Tuschelinien verdicken -> kraeftige Comic-Kontur, auch bei 57 mm Breite lesbar
3. Rasterpunkte (Ben-Day) in den Papierflaechen, zum Rand hin dichter
4. Radiale Speedlines hinter dem Motiv

Alles deterministisch: dasselbe Bild ergibt immer dieselbe Ausgabe.
"""

from __future__ import annotations

import math

import numpy as np

from PIL import Image, ImageChops, ImageDraw, ImageFilter

PAPER = (244, 241, 232)
INK = (28, 27, 24)
RED = (168, 50, 47)


def _hex(c: str) -> tuple[int, int, int]:
    c = c.lstrip("#")
    return int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16)


def _mix(a, b, t: float):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def _palette_map(img: Image.Image, accent: tuple[int, int, int]) -> Image.Image:
    """Zieht jeden Pixel auf die naechste Palettenfarbe (mit Zwischenstufen)."""
    colors = [
        PAPER,
        _mix(PAPER, INK, 0.18),        # leichter Schatten auf Papier
        INK,
        RED,
        _mix(RED, INK, 0.35),
        _mix(RED, PAPER, 0.55),
        accent,
        _mix(accent, INK, 0.38),
        _mix(accent, PAPER, 0.50),
        _mix(accent, PAPER, 0.80),
    ]
    flat = []
    for c in colors:
        flat.extend(c)
    flat.extend(flat[:3] * (256 - len(colors)))
    pal = Image.new("P", (1, 1))
    pal.putpalette(flat)
    return img.quantize(palette=pal, dither=Image.Dither.NONE).convert("RGB")


def _ink_mask(img: Image.Image) -> Image.Image:
    return img.convert("L").point(lambda v: 255 if v < 70 else 0)


def _box_sum(a: np.ndarray, r: int) -> np.ndarray:
    """Summe ueber ein (2r+1)^2-Fenster je Pixel (Integralbild)."""
    p = np.pad(a, ((r + 1, r), (r + 1, r))).cumsum(0).cumsum(1)
    k = 2 * r + 1
    return p[k:, k:] - p[:-k, k:] - p[k:, :-k] + p[:-k, :-k]


def _drop_specks(ink: Image.Image, inner: int = 3, outer: int = 6) -> Image.Image:
    """Entfernt freistehende Punkte (alte Rasterpunkte, Staub) aus der Tuschemaske.

    Ein Pixel gehoert zu einem Punkt, wenn um ihn herum ein leerer Ring liegt:
    alle Tusche im grossen Fenster liegt schon im kleinen. Linien, Schraffur und
    Gesichtszuege reichen immer in den Ring hinein und bleiben erhalten.
    """
    a = (np.asarray(ink) > 0).astype(np.int32)
    isolated = (a > 0) & (_box_sum(a, outer) == _box_sum(a, inner))
    spots = Image.fromarray((isolated * 255).astype(np.uint8)).filter(
        ImageFilter.MaxFilter(2 * inner + 1))
    return ImageChops.subtract(ink, spots)


def _paper_mask(img: Image.Image) -> Image.Image:
    """Maske aller (fast) papierweissen Pixel."""
    diff = ImageChops.difference(img, Image.new("RGB", img.size, PAPER)).convert("L")
    return diff.point(lambda v: 255 if v < 26 else 0)


def _background(paper: Image.Image, ink: Image.Image) -> Image.Image:
    """Papierflaeche, die vom Bildrand aus erreichbar ist = Hintergrund.

    Die Tusche wird fuer die Suche verdickt, damit kleine Luecken in Konturen das
    Raster nicht ins Motiv laufen lassen.
    """
    barrier = ink.filter(ImageFilter.MaxFilter(9))
    open_paper = ImageChops.subtract(paper, barrier)
    w, h = open_paper.size
    fill = open_paper.copy()
    px = fill.load()
    seeds = [(x, 0) for x in range(0, w, 6)] + [(x, h - 1) for x in range(0, w, 6)]
    seeds += [(0, y) for y in range(0, h, 6)] + [(w - 1, y) for y in range(0, h, 6)]
    for s in seeds:
        if px[s] == 255:
            ImageDraw.floodfill(fill, s, 128)
    bg = fill.point(lambda v: 255 if v == 128 else 0)
    # Rand zur Kontur wieder schliessen (nur innerhalb von Papier)
    grown = bg.filter(ImageFilter.MaxFilter(9))
    return ImageChops.darker(grown, paper)


def _halftone(size: tuple[int, int], accent: tuple[int, int, int], step: int) -> Image.Image:
    """Ben-Day-Raster: Punktgroesse waechst zum Rand hin (Comic-Vignette)."""
    w, h = size
    layer = Image.new("RGB", size, PAPER)
    d = ImageDraw.Draw(layer)
    dot = _mix(accent, PAPER, 0.58)
    cx, cy = w / 2, h / 2
    rmax = math.hypot(cx, cy)
    for row, y in enumerate(range(0, h + step, step)):
        off = step / 2 if row % 2 else 0
        for x in range(int(-step + off), w + step, step):
            t = math.hypot(x - cx, y - cy) / rmax
            r = step * (0.10 + 0.34 * max(0.0, t - 0.18) / 0.82)
            if r < 0.9:
                continue
            d.ellipse((x - r, y - r, x + r, y + r), fill=dot)
    return layer


def _speedlines(size: tuple[int, int], accent: tuple[int, int, int], rays: int = 28) -> Image.Image:
    """Radiale Strahlen aus der Bildmitte, abwechselnd hell/dunkel."""
    w, h = size
    layer = Image.new("RGB", size, PAPER)
    d = ImageDraw.Draw(layer)
    cx, cy = w / 2, h * 0.55
    far = math.hypot(w, h)
    light = _mix(accent, PAPER, 0.88)
    for i in range(rays):
        if i % 2:
            continue
        a0 = 2 * math.pi * i / rays
        a1 = 2 * math.pi * (i + 1) / rays
        d.polygon([
            (cx, cy),
            (cx + math.cos(a0) * far, cy + math.sin(a0) * far),
            (cx + math.cos(a1) * far, cy + math.sin(a1) * far),
        ], fill=light)
    return layer


def comicify(img: Image.Image, accent_hex: str) -> Image.Image:
    accent = _hex(accent_hex)
    img = img.convert("RGB")
    w = img.width

    # 1. Leicht glaetten (KI-Rauschen raus), dann auf Palette ziehen
    work = img.filter(ImageFilter.MedianFilter(3))
    work = _palette_map(work, accent)
    work = work.filter(ImageFilter.ModeFilter(3))

    # 2. Lose Punkte weg, Linien verdicken (skaliert mit der Bildbreite)
    ink = _ink_mask(work)
    lines = _drop_specks(ink)
    specks = ImageChops.subtract(ink, lines)
    work = Image.composite(Image.new("RGB", work.size, PAPER), work, specks)
    grown = lines.filter(ImageFilter.MaxFilter(3 if w < 1300 else 5))
    grown = grown.filter(ImageFilter.GaussianBlur(0.7)).point(lambda v: 255 if v > 100 else 0)
    work = Image.composite(Image.new("RGB", work.size, INK), work, grown)

    # 3./4. Nur der Hintergrund bekommt Strahlen + Raster
    bg_fx = ImageChops.multiply(
        _speedlines(work.size, accent),
        _halftone(work.size, accent, max(11, w // 80)),
    )
    bg = _background(_paper_mask(work), grown)
    work = Image.composite(bg_fx, work, bg)

    return work


def _panel_bbox(img: Image.Image, tol: int = 40) -> tuple[int, int, int, int]:
    """Rahmen des eigentlichen Bildes auf einfarbigem Rand (Farbe aus den Ecken)."""
    a = np.asarray(img.convert("RGB")).astype(np.int16)
    h, w, _ = a.shape
    corners = np.array([a[2, 2], a[2, w - 3], a[h - 3, 2], a[h - 3, w - 3]])
    bg = np.median(corners, axis=0)
    content = np.abs(a - bg).sum(axis=2) > tol
    cols = np.where(content.mean(axis=0) > 0.02)[0]
    rows = np.where(content.mean(axis=1) > 0.02)[0]
    if cols.size == 0 or rows.size == 0:
        return 0, 0, w, h
    return int(cols[0]), int(rows[0]), int(cols[-1]) + 1, int(rows[-1]) + 1


def fit_panel(img: Image.Image, accent_hex: str, aspect: float) -> Image.Image:
    """Bringt ein Motiv auf das Seitenverhaeltnis des Kartenfensters.

    Vollflaechige Bilder bleiben unveraendert (die Karte beschneidet mittig).
    Liegt das Motiv als Panel auf leerem Rand, wird es ausgeschnitten:
      - fast passend -> mittig auf `aspect` zugeschnitten
      - deutlich schmaler (Hochformat) -> komplett, mit Tuscherahmen und
        Versatzschatten auf Raster + Strahlen in der Kartenfarbe
    """
    img = img.convert("RGB")
    w, h = img.size
    x0, y0, x1, y1 = _panel_bbox(img)
    if (x1 - x0) > 0.96 * w and (y1 - y0) > 0.96 * h:
        return img

    panel = img.crop((x0, y0, x1, y1))
    pw, ph = panel.size
    if pw / ph >= aspect * 0.86:
        # Leichter Zuschnitt reicht
        if pw / ph > aspect:
            nw = round(ph * aspect)
            return panel.crop(((pw - nw) // 2, 0, (pw - nw) // 2 + nw, ph))
        nh = round(pw / aspect)
        return panel.crop((0, (ph - nh) // 2, pw, (ph - nh) // 2 + nh))

    accent = _hex(accent_hex)
    out_h = max(h, 900)
    out_w = round(out_h * aspect)
    canvas = ImageChops.multiply(
        _speedlines((out_w, out_h), accent, rays=36),
        _halftone((out_w, out_h), accent, max(12, out_w // 75)),
    )
    # Panel auf 90 % Hoehe, mit dicker Kontur und hartem Schatten
    border = max(5, out_h // 140)
    shadow = border * 2
    target_h = round(out_h * 0.90) - 2 * border - shadow
    scale = target_h / ph
    panel = panel.resize((round(pw * scale), target_h), Image.LANCZOS)
    framed = Image.new("RGB", (panel.width + 2 * border, panel.height + 2 * border), INK)
    framed.paste(panel, (border, border))
    px = (out_w - framed.width - shadow) // 2
    py = (out_h - framed.height - shadow) // 2
    d = ImageDraw.Draw(canvas)
    d.rectangle((px + shadow, py + shadow, px + shadow + framed.width, py + shadow + framed.height), fill=INK)
    canvas.paste(framed, (px, py))
    return canvas


if __name__ == "__main__":
    import sys

    src, accent, dst = sys.argv[1], sys.argv[2], sys.argv[3]
    comicify(Image.open(src), accent).save(dst)
    print(dst)
