#!/usr/bin/env python3
"""Builds the Fourfold typefaces: "Quarter Court" (display: original geometric capitals, figures and punctuation) and "Quarter
Text" (the same hand with a lower case, for running text). Drawn as centre-line strokes (lines and elliptic arcs) and
expanded to outlines. Standard library only.

    python3 tools/ui/build_ui_font.py            writes game/assets/fonts/quarter_{regular,bold,text,text_bold}.ttf

In the display cuts the lower-case code points map to the capitals; anything missing falls back to the engine's default font (UiStyle.display_font).
"""
import math
import os
import struct

UPM, CAP = 1000, 700
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "assets", "fonts")
STEP = 5.0  # degrees per outline segment on arcs


def arc(cx, cy, rx, ry, a0, a1):
    n = max(2, int(math.ceil(abs(a1 - a0) / STEP)))
    return [(cx + rx * math.cos(math.radians(a0 + (a1 - a0) * i / n)), cy + ry * math.sin(math.radians(a0 + (a1 - a0) * i / n)))
            for i in range(n + 1)]


def dedupe(p):
    out = [p[0]]
    for q in p[1:]:
        if math.dist(out[-1], q) > 0.5:
            out.append(q)
    return out


def offset_side(p, d, closed):
    """Points of `p` moved d to the left of travel, mitred."""
    n = len(p)
    out = []
    for i in range(n):
        a = p[(i - 1) % n] if (closed or i > 0) else None
        b = p[i]
        c = p[(i + 1) % n] if (closed or i < n - 1) else None
        dirs = []
        for u, v in ((a, b), (b, c)):
            if u is not None and v is not None:
                l = math.dist(u, v)
                dirs.append(((v[0] - u[0]) / l, (v[1] - u[1]) / l))
        if len(dirs) == 1:
            nx, ny, k = -dirs[0][1], dirs[0][0], 1.0
        else:
            nx, ny = -(dirs[0][1] + dirs[1][1]), dirs[0][0] + dirs[1][0]
            l = math.hypot(nx, ny) or 1.0
            nx, ny = nx / l, ny / l
            k = 1.0 / max(0.3, nx * -dirs[0][1] + ny * dirs[0][0])
        out.append((b[0] + nx * d * k, b[1] + ny * d * k))
    return out


def area(p):
    return 0.5 * sum(p[i][0] * p[(i + 1) % len(p)][1] - p[(i + 1) % len(p)][0] * p[i][1] for i in range(len(p)))


def clip_y(p, y, keep_above):
    out = []
    for i in range(len(p)):
        a, b = p[i], p[(i + 1) % len(p)]
        ia, ib = ((a[1] >= y) == keep_above or a[1] == y), ((b[1] >= y) == keep_above or b[1] == y)
        if ia:
            out.append(a)
        if ia != ib:
            t = (y - a[1]) / (b[1] - a[1])
            out.append((a[0] + (b[0] - a[0]) * t, y))
    return out


class Pen:
    def __init__(self, w):
        self.w, self.h, self.contours = w, w / 2, []

    def _add(self, poly, clockwise=True):
        poly = dedupe(poly)
        if math.dist(poly[0], poly[-1]) < 0.5:
            poly = poly[:-1]
        if (area(poly) < 0) != clockwise:
            poly = poly[::-1]
        self.contours.append([(round(x), round(y)) for x, y in poly])

    def stroke(self, *parts, closed=False, clip=False, w=None):
        """parts: points or lists of points joined into one centre line."""
        pts = []
        for q in parts:
            pts += q if isinstance(q, list) else [q]
        pts = dedupe(pts)
        d = (w or self.w) / 2
        if closed:
            if math.dist(pts[0], pts[-1]) < 0.5:
                pts = pts[:-1]
            l, r = offset_side(pts, d, True), offset_side(pts, -d, True)
            if abs(area(l)) < abs(area(r)):
                l, r = r, l
            self._add(l, True)
            self._add(r, False)
            return
        poly = offset_side(pts, d, False) + offset_side(pts, -d, False)[::-1]
        if clip:
            poly = clip_y(clip_y(poly, 0, True), CAP, False)
        self._add(poly)

    def diag(self, x0, y0, x1, y1):
        """A straight stroke whose ends are cut flat on the baseline / cap line."""
        dx, dy = x1 - x0, y1 - y0
        k = 0.4
        self.stroke((x0 - dx * k * (y0 in (0, CAP)), y0 - dy * k * (y0 in (0, CAP))),
                    (x1 + dx * k * (y1 in (0, CAP)), y1 + dy * k * (y1 in (0, CAP))), clip=True)

    def box(self, x0, y0, x1, y1):
        self._add([(x0, y0), (x1, y0), (x1, y1), (x0, y1)])


def glyphs(w):
    """name/char -> (advance, contours). `w` = stroke weight."""
    h, T, G = w / 2, CAP - w / 2, {}
    sb, rb = 62 - (w - 84) * 0.25, 40 - (w - 84) * 0.2   # side bearings: straight / round

    def glyph(ch, width, draw, l=None, r=None):
        p = Pen(w)
        draw(p, width)
        l, r = sb if l is None else l, sb if r is None else r
        G[ch] = (round(width + l + r), [[(round(x + l), y) for x, y in c] for c in p.contours])

    # Diagonals: horizontal half width of a slanted stroke.
    def slant(dx, dy):
        return h * math.hypot(dx, dy) / abs(dy)

    def g_a(p, W):
        s = slant(W / 2 - h, CAP)
        p.diag(s, 0, W / 2, CAP)
        p.diag(W - s, 0, W / 2, CAP)
        y = 190
        t = y / CAP
        p.stroke((s + (W / 2 - s) * t, y), (W - s - (W / 2 - s) * t, y))
    glyph("A", 650, g_a, 14, 14)

    def bowl(p, x, y0, y1, right):
        r = (y1 - y0) / 2
        p.stroke((x, y1), arc(right - r, (y0 + y1) / 2, r, r, 90, -90), (x, y0))

    M = CAP * 0.51
    def g_b(p, W):
        p.stroke((h, 0), (h, CAP))
        bowl(p, h, M, T, W - h - 34)
        bowl(p, h, h, M, W - h)
    glyph("B", 500, g_b, sb, rb)

    def g_c(p, W):
        r = CAP / 2 - h
        p.stroke(arc(W / 2 + 20, CAP / 2, r + 10, r, 46, 314))
    glyph("C", 640, g_c, rb, 8)

    def g_d(p, W):
        r = CAP / 2 - h
        p.stroke((h, 0), (h, CAP))
        p.stroke((h, T), arc(W - h - r, CAP / 2, r, r, 90, -90), (h, h))
    glyph("D", 640, g_d, sb, rb)

    def g_e(p, W):
        p.stroke((W, T), (h, T), (h, h), (W, h))
        p.stroke((h, M), (W * 0.86, M))
    glyph("E", 430, g_e, sb, 34)

    def g_f(p, W):
        p.stroke((W, T), (h, T), (h, 0))
        p.stroke((h, M - 20), (W * 0.86, M - 20))
    glyph("F", 420, g_f, sb, 18)

    def g_g(p, W):
        r = CAP / 2 - h
        cx = W / 2 + 6
        a = arc(cx, CAP / 2, r + 10, r, 46, 325)
        p.stroke(a)
        p.stroke((cx + 60, CAP * 0.44), (W - h - 6, CAP * 0.44), (W - h - 6, 70))
    glyph("G", 690, g_g, rb, sb)

    def g_h(p, W):
        p.stroke((h, 0), (h, CAP))
        p.stroke((W - h, 0), (W - h, CAP))
        p.stroke((h, M), (W - h, M))
    glyph("H", 580, g_h)
    glyph("I", w, lambda p, W: p.stroke((h, 0), (h, CAP)))

    def g_j(p, W):
        r = (W - w) / 2
        p.stroke((W - h, CAP), arc(W / 2, r + h, r, r, 0, -150))
    glyph("J", 360, g_j, 22, sb)

    def g_k(p, W):
        p.stroke((h, 0), (h, CAP))
        s = slant(W - w, CAP - 210)
        p.diag(h + 10, 215, W - s, CAP)
        tx = h + 10 + (W - s - h - 10) * 0.34
        ty = 215 + (CAP - 215) * 0.34
        p.diag(tx, ty, W - s + 14, 0)
    glyph("K", 540, g_k, sb, 12)
    glyph("L", 410, lambda p, W: p.stroke((h, CAP), (h, h), (W, h)), sb, 18)

    def g_m(p, W):
        s = slant(W / 2 - w, CAP)
        p.stroke((h, 0), (h, CAP))
        p.stroke((W - h, 0), (W - h, CAP))
        p.diag(s, CAP, W / 2, 90)
        p.diag(W - s, CAP, W / 2, 90)
        p.stroke((W / 2 - s, 90 - 0), (W / 2 + s, 90), w=2)
    glyph("M", 740, g_m)

    def g_n(p, W):
        p.stroke((h, 0), (h, CAP))
        p.stroke((W - h, 0), (W - h, CAP))
        s = slant(W - w * 1.4, CAP)
        p.diag(s, CAP, W - s, 0)
    glyph("N", 610, g_n)

    def ring(p, W):
        p.stroke(arc(W / 2, CAP / 2, W / 2 - h, CAP / 2 - h, 0, 355), closed=True)
    glyph("O", 730, ring, rb, rb)

    def g_p(p, W):
        p.stroke((h, 0), (h, CAP))
        bowl(p, h, 270, T, W - h)
    glyph("P", 480, g_p, sb, 26)

    def g_q(p, W):
        ring(p, W)
        p.stroke((W * 0.56, 190), (W * 0.93, -40))
    glyph("Q", 730, g_q, rb, rb)

    def g_r(p, W):
        p.stroke((h, 0), (h, CAP))
        bowl(p, h, 290, T, W - h - 20)
        p.diag(W * 0.42, 290, W - slant(W * 0.5, 290) + 8, 0)
    glyph("R", 510, g_r, sb, 14)

    def g_s(p, W):
        tot = (CAP - w) / 2
        r1, r2 = tot * 0.475, tot * 0.525
        p.stroke(arc(W / 2, T - r1, W / 2 - h - 14, r1, 28, 270)[:-1], arc(W / 2, h + r2, W / 2 - h, r2, 90, -152))
    glyph("S", 470, g_s, 34, 38)

    def g_t(p, W):
        p.stroke((0, T), (W, T))
        p.stroke((W / 2, 0), (W / 2, T))
    glyph("T", 510, g_t, 18, 18)

    def g_u(p, W):
        r = W / 2 - h
        p.stroke((h, CAP), arc(W / 2, r + h, r, r, 180, 360), (W - h, CAP))
    glyph("U", 580, g_u, sb - 4, sb - 4)

    def g_v(p, W):
        s = slant(W / 2 - h, CAP)
        p.diag(s, CAP, W / 2, 0)
        p.diag(W - s, CAP, W / 2, 0)
    glyph("V", 640, g_v, 12, 12)

    def g_w(p, W):
        s = slant(W / 4 - h, CAP)
        for a, b in ((s, W * 0.27), (W * 0.5, W * 0.27), (W * 0.5, W * 0.73), (W - s, W * 0.73)):
            p.diag(a, CAP, b, 0)
    glyph("W", 920, g_w, 12, 12)

    def g_x(p, W):
        s = slant(W - w * 1.2, CAP)
        p.diag(s, CAP, W - s, 0)
        p.diag(W - s, CAP, s, 0)
    glyph("X", 570, g_x, 14, 14)

    def g_y(p, W):
        s = slant(W / 2 - h, 410)
        p.stroke((W / 2, 0), (W / 2, 300))
        p.diag(s, CAP, W / 2, 285)
        p.diag(W - s, CAP, W / 2, 285)
    glyph("Y", 580, g_y, 8, 8)

    def g_z(p, W):
        p.stroke((10, T), (W - 10, T))
        p.stroke((0, h), (W, h))
        s = slant(W - w * 1.2, CAP)
        p.diag(s, 0, W - s, CAP)
    glyph("Z", 530, g_z, 34, 34)

    # Figures: one advance (540) so running numbers do not jitter.
    def fig(ch, W, draw):
        side = (540 - W) / 2
        glyph(ch, W, draw, side, side)

    fig("0", 460, ring)

    def g_1(p, W):
        p.stroke((W * 0.62, 0), (W * 0.62, CAP))
        p.stroke((W * 0.62, T - 6), (W * 0.1, CAP * 0.74))
    fig("1", 300, g_1)

    def g_2(p, W):
        r = W / 2 - h
        a = arc(W / 2, T - r, r, r, 168, -38)
        p.stroke(a, (h + 26, h))
        p.stroke((0, h), (W, h))
    fig("2", 450, g_2)

    def g_3(p, W):
        r1, r2 = (T - M) / 2, (M - h) / 2
        p.stroke(arc(W / 2 - 6, T - r1, W / 2 - h - 16, r1, 150, -90), (W * 0.36, M))
        p.stroke((W * 0.36, M), arc(W / 2 - 6, h + r2, W / 2 - h + 4, r2, 90, -152))
    fig("3", 450, g_3)

    def g_4(p, W):
        p.stroke((W * 0.74, 0), (W * 0.74, CAP))
        p.stroke((W * 0.72, T - 4), (h, 170), (W, 170))
    fig("4", 490, g_4)

    def g_5(p, W):
        r = 222 - h / 2
        p.stroke((W - 26, T), (h + 28, T), (h + 14, M + 20), arc(W / 2 - 4, h + r, W / 2 - h + 4, r, 118, -150))
    fig("5", 450, g_5)

    def six(p, W, flip):
        r = W / 2 - h
        pts = [arc(W / 2, h + r * 0.98, r, r * 0.98, 0, 355)]
        tail = [(h + 1, h + r)] + arc(W / 2 + 26, h + r + 40, r + 26, T - h - r - 40, 180, 62)
        if flip:
            pts = [[(W - x, CAP - y) for x, y in pts[0]]]
            tail = [(W - x, CAP - y) for x, y in tail]
        p.stroke(*pts, closed=True)
        p.stroke(tail)
    fig("6", 460, lambda p, W: six(p, W, False))
    fig("9", 460, lambda p, W: six(p, W, True))

    def g_7(p, W):
        p.stroke((0, T), (W, T))
        s = slant(W * 0.55, CAP)
        p.diag(W * 0.32, 0, W - s, CAP)
    fig("7", 430, g_7)

    def g_8(p, W):
        r1, r2 = (T - M - 6) / 2, (M + 6 - h) / 2
        p.stroke(arc(W / 2, T - r1, W / 2 - h - 20, r1, 0, 355), closed=True)
        p.stroke(arc(W / 2, h + r2, W / 2 - h, r2, 0, 355), closed=True)
    fig("8", 460, g_8)

    d = w * 1.18
    dot = lambda p, x, y: p.box(x, y, x + d, y + d)
    glyph(".", d, lambda p, W: dot(p, 0, 0), 50, 50)
    glyph("·", d, lambda p, W: dot(p, 0, CAP / 2 - d / 2), 90, 90)
    glyph(":", d, lambda p, W: (dot(p, 0, 60), dot(p, 0, 400)), 60, 60)
    glyph(",", d, lambda p, W: (dot(p, 0, 0), p.stroke((d * 0.66, 10), (d * 0.2, -110), w=w * 0.7)), 50, 50)
    glyph("'", w, lambda p, W: p.stroke((h, CAP), (h, CAP - 200), w=w * 0.9), 40, 40)
    glyph("’", w, lambda p, W: p.stroke((h, CAP), (h, CAP - 200), w=w * 0.9), 40, 40)
    glyph("-", 260, lambda p, W: p.stroke((0, 320), (W, 320)), 50, 50)
    glyph("–", 420, lambda p, W: p.stroke((0, 320), (W, 320)), 50, 50)
    glyph("—", 640, lambda p, W: p.stroke((0, 320), (W, 320)), 50, 50)
    glyph("+", 400, lambda p, W: (p.stroke((0, 320), (W, 320)), p.stroke((W / 2, 120), (W / 2, 520))), 60, 60)
    glyph("×", 320, lambda p, W: (p.stroke((20, 180), (W - 20, 460)), p.stroke((20, 460), (W - 20, 180))), 50, 50)
    glyph("/", 330, lambda p, W: p.diag(slant(200, CAP), 0, W - slant(200, CAP), CAP), 30, 30)
    glyph("!", d, lambda p, W: (dot(p, 0, 0), p.stroke((d / 2, 210), (d / 2, CAP))), 60, 60)

    def g_q2(p, W):
        r = 150
        p.stroke(arc(W / 2, T - r, W / 2 - h, r, 165, -60), (W / 2, 290), (W / 2, 205))
        dot(p, W / 2 - d / 2, 0)
    glyph("?", 400, g_q2, 30, 30)

    def g_pct(p, W):
        p.diag(150, 0, W - 150, CAP)
        for cx, cy in ((130, CAP - 150), (W - 130, 150)):
            p.stroke(arc(cx, cy, 130 - h, 150 - h, 0, 355), closed=True, w=w * 0.86)
    glyph("%", 660, g_pct, 30, 30)
    glyph("(", 180, lambda p, W: p.stroke(arc(330, 330, 330 - h, 440, 128, 232)), 60, 20)
    glyph(")", 180, lambda p, W: p.stroke(arc(-150, 330, 330 - h, 440, 52, -52)), 20, 60)

    def g_amp(p, W):
        p.stroke((W, 0), (W * 0.2, CAP * 0.66), arc(W * 0.42, T - 130, 118, 130, 190, -60),
                 (W * 0.2, 330), arc(W * 0.38, h + 165, W * 0.38 - h, 165, 118, 330), (W * 0.93, 330))
    glyph("&", 600, g_amp, 36, 20)
    glyph(">", 340, lambda p, W: p.stroke((h, 520), (W - h, 320), (h, 120)), 50, 50)
    glyph("<", 340, lambda p, W: p.stroke((W - h, 520), (h, 320), (W - h, 120)), 50, 50)
    glyph("→", 620, lambda p, W: (p.stroke((0, 320), (W - w, 320)), p.stroke((W - 210, 520), (W - h, 320), (W - 210, 120))), 50, 50)
    glyph("°", 240, lambda p, W: p.stroke(arc(120, CAP - 120, 120 - h * 0.8, 120 - h * 0.8, 0, 355), closed=True, w=w * 0.8), 30, 30)
    G[" "] = (260, [])
    G[".notdef"] = (400, [[(40, 0), (40, 700), (360, 700), (360, 0)], [(90, 50), (310, 50), (310, 650), (90, 650)]])
    return G



def lowercase(w, G):
    """Lower case for running text: x-height 505, ascender 745, descender -205, single-storey a and g."""
    h, X, A, D = w / 2, 505, 745, -205
    rb, sb = 44, 68

    def glyph(ch, width, draw, l=sb, r=sb):
        p = Pen(w)
        draw(p, width)
        G[ch] = (round(width + l + r), [[(round(x + l), y) for x, y in c] for c in p.contours])

    def bowl(p, W):
        p.stroke(arc(W / 2, X / 2, W / 2 - h, X / 2 - h + 6, 0, 355), closed=True)

    def cut(p, x0, y0, x1, y1, lo=0, hi=X):
        k = 0.5
        dx, dy = x1 - x0, y1 - y0
        q = offset_side([(x0 - dx * k, y0 - dy * k), (x1 + dx * k, y1 + dy * k)], h, False)
        q += offset_side([(x0 - dx * k, y0 - dy * k), (x1 + dx * k, y1 + dy * k)], -h, False)[::-1]
        p._add(clip_y(clip_y(q, lo, True), hi, False))

    B = 478
    glyph("o", B + 10, bowl, rb, rb)
    glyph("a", B, lambda p, W: (bowl(p, W), p.box(W - w, 0, W, X)), rb, sb)
    glyph("d", B, lambda p, W: (bowl(p, W), p.box(W - w, 0, W, A)), rb, sb)
    glyph("q", B, lambda p, W: (bowl(p, W), p.box(W - w, D, W, X)), rb, sb)
    glyph("b", B, lambda p, W: (bowl(p, W), p.box(0, 0, w, A)), sb, rb)
    glyph("p", B, lambda p, W: (bowl(p, W), p.box(0, D, w, X)), sb, rb)

    def g_g(p, W):
        bowl(p, W)
        p.stroke((W - h, X), (W - h, D + 175 + h), arc(W / 2 - 6, D + 165 + h, W / 2 - h + 6, 165, 0, -140))
    glyph("g", B, g_g, rb, sb)
    glyph("c", 430, lambda p, W: p.stroke(arc(B / 2, X / 2, B / 2 - h, X / 2 - h + 6, 48, 312)), rb, 26)
    glyph("e", B - 4, lambda p, W: (p.stroke(arc(W / 2, X / 2, W / 2 - h, X / 2 - h + 6, 0, 318)), p.stroke((h * 0.6, X / 2 - 4), (W - 2, X / 2 - 4), w=w * 0.88)), rb, rb - 4)

    def arch(p, x0, x1, top=X):
        r = (x1 - x0) / 2
        p.stroke((x0, X - h - r * 0.98), arc((x0 + x1) / 2, X - h - r * 0.98 + 4, r, r * 0.98, 180, 0), (x1, 0))
    glyph("n", 424, lambda p, W: (p.box(0, 0, w, X), arch(p, h, W - h)), sb, sb - 6)
    glyph("h", 424, lambda p, W: (p.box(0, 0, w, A), arch(p, h, W - h)), sb, sb - 6)
    glyph("m", 700, lambda p, W: (p.box(0, 0, w, X), arch(p, h, W / 2), arch(p, W / 2, W - h)), sb, sb - 6)

    def g_u(p, W):
        r = (W - w) / 2
        p.stroke((h, X), arc(W / 2, h + r * 0.98 - 4, r, r * 0.98, 180, 360), (W - h, X))
        p.box(W - w, 0, W, X)
    glyph("u", 424, g_u, sb - 6, sb)
    glyph("r", 262, lambda p, W: (p.box(0, 0, w, X), p.stroke((h, X - h - 190), arc(h + 196, X - h - 192, 196, 196, 180, 84))), sb, 8)
    glyph("i", w, lambda p, W: (p.box(0, 0, w, X), p.box(-w * 0.12, 618, w * 1.12, 618 + w * 1.24)), sb, sb)
    glyph("l", w, lambda p, W: p.box(0, 0, w, A), sb, sb)
    glyph("j", w, lambda p, W: (p.stroke((h, X), arc(-70, D + 105 + h, 70 + h, 105, 0, -80)), p.box(-w * 0.12, 618, w * 1.12, 618 + w * 1.24)), sb, sb)
    glyph("t", 270, lambda p, W: (p.stroke((95, 655), (95, 135), arc(95 + 118, 135, 118, 135 - h, 180, 290)), p.stroke((0, X - h * 0.92), (W - 18, X - h * 0.92), w=w * 0.92)), 14, 22)
    glyph("f", 262, lambda p, W: (p.stroke((100, 0), (100, A - 150), arc(100 + 130, A - 150, 130, 150 - h, 180, 82)), p.stroke((0, X - h * 0.92), (W - 20, X - h * 0.92), w=w * 0.92)), 14, 4)

    def g_s(p, W):
        t = (X - w) / 2
        r1, r2 = t * 0.485, t * 0.515
        p.stroke(arc(W / 2, X - h - r1 + 4, W / 2 - h - 6, r1, 30, 268)[:-1], arc(W / 2, h + r2 - 4, W / 2 - h, r2, 90, -150))
    glyph("s", 356, g_s, 36, 38)
    s = h * 1.12
    glyph("v", 456, lambda p, W: (cut(p, s, X, W / 2, 0), cut(p, W - s, X, W / 2, 0)), 10, 10)
    glyph("w", 700, lambda p, W: [cut(p, a, X, b, 0) for a, b in ((s, W * 0.27), (W / 2, W * 0.27), (W / 2, W * 0.73), (W - s, W * 0.73))], 10, 10)
    glyph("x", 430, lambda p, W: (cut(p, s * 1.2, X, W - s * 1.2, 0), cut(p, W - s * 1.2, X, s * 1.2, 0)), 14, 14)
    glyph("y", 456, lambda p, W: (cut(p, s, X, W / 2 + 8, 0), cut(p, W - s, X, W / 2 - (W / 2 - s) * 0.405, D, D, X)), 10, 10)
    glyph("z", 390, lambda p, W: (p.stroke((6, X - h), (W - 6, X - h)), p.stroke((0, h), (W, h)), cut(p, s * 1.3, 0, W - s * 1.3, X)), 34, 34)
    glyph("k", 400, lambda p, W: (p.box(0, 0, w, A), p._add(clip_y(offset_side([(h, 178), (W + 40, X + 86)], h, False) + offset_side([(h, 178), (W + 40, X + 86)], -h, False)[::-1], X, False)), p._add(clip_y(offset_side([(W * 0.40, 318), (W + 44, -92)], h, False) + offset_side([(W * 0.40, 318), (W + 44, -92)], -h, False)[::-1], 0, True))), sb, 26)
    glyph('"', 150, lambda p, W: [p.stroke((x, CAP - 190), (x, CAP + 10), w=w * 0.9) for x in (20, 130)], 40, 40)
    glyph(";", w * 1.24, lambda p, W: (p.box(0, 380, W, 380 + W), p.box(0, 0, W, W), p.stroke((W * 0.62, W * 0.5), (W * 0.30, -118), w=w * 0.78)), 48, 48)
    q = w * 0.9
    for ch, sgn in (("\u201c", 0), ("\u201d", 1)):
        glyph(ch, 200, lambda p, W: [p.stroke((x + (0 if sgn else 34), CAP - 180), (x + (34 if sgn else 0) + 6, CAP + 10), w=q) for x in (40, 160)], 30, 30)
    for f in "0123456789":           # figures at the height of the text
        adv, cs = G[f]
        G[f] = (round(adv * 0.97), cs)
    G[" "] = (248, [])


KERN = {"AV": -60, "VA": -60, "AT": -60, "TA": -60, "AW": -40, "WA": -40, "AY": -70, "YA": -70, "LT": -70, "LV": -60, "LY": -70,
        "FA": -50, "PA": -60, "TO": -20, "OT": -20, "RT": -18, "RV": -20, "RY": -24, "DA": -24, "OA": -24, "AO": -24, "AC": -22,
        "AG": -22, "LO": -20, "FO": -10, "KO": -26, "TR": 0, "OV": -20, "VO": -24, "OY": -30, "YO": -34, "7.": -60, "WO": -14}

# Running text: open sides of r, t, f, v, w, y and k drawn closer, and the capitals that hang over a small letter.
for _a, _bs, _v in (("r", "acdegoq", -30), ("r", ".,", -72), ("r", "t", 8), ("r", "vwy", 12), ("t", "ao", -8), ("t", "t", -6), ("f", "aceo", -20), ("f", ".,", -40), ("f", "f", -8),
                    ("f", "'\u2019\"\u201d?!", 34), ("vwy", "acdegoq", -20), ("vwy", ".,", -58), ("ce", "vwy", -8), ("obp", "vwyx", -16), ("ahmn", "vwy", -8), ("k", "ceo", -20),
                    ("x", "ceo", -16), ("T", "aceoqsg", -66), ("T", "rmnupwvyz", -48), ("T", ".,:-", -60), ("VW", "aceoqgds", -34), ("VW", ".,", -60), ("Y", "aceoqgds", -58),
                    ("Y", ".,", -70), ("P", ".,", -80), ("P", "aeo", -16), ("F", ".,", -66), ("F", "aeo", -18), ("L", "vy", -34), ("RK", "aeovy", -14), ("A", "tvwy", -24)):
    for _x in _a:
        for _y in _bs:
            KERN.setdefault(_x + _y, _v)


def build(name, style, weight_class, stroke, path, text=False):
    G = glyphs(stroke)
    if text:
        lowercase(stroke, G)
    order = [".notdef", " "] + sorted(k for k in G if len(k) == 1 and k != " ")
    gid = {c: i for i, c in enumerate(order)}
    glyf, loca, hmtx = b"", [0], b""
    boxes, max_pts, max_ctr = [], 0, 0
    for c in order:
        adv, cs = G[c]
        xs = [x for k in cs for x, _ in k]
        ys = [y for k in cs for _, y in k]
        lsb = min(xs) if xs else 0
        hmtx += struct.pack(">Hh", adv, lsb)
        if cs:
            box = (min(xs), min(ys), max(xs), max(ys))
            boxes.append(box)
            d = struct.pack(">hhhhh", len(cs), *box)
            end, flags, dx, dy, px, py = -1, b"", b"", b"", 0, 0
            for k in cs:
                end += len(k)
                d += struct.pack(">H", end)
            for k in cs:
                for x, y in k:
                    flags += b"\x01"
                    dx += struct.pack(">h", x - px)
                    dy += struct.pack(">h", y - py)
                    px, py = x, y
            max_pts, max_ctr = max(max_pts, end + 1), max(max_ctr, len(cs))
            d = bytearray(d + struct.pack(">H", 0))
            fl = bytearray(flags)
            fl[0] |= 0x40  # OVERLAP_SIMPLE: strokes overlap at the joins
            d = bytes(d) + bytes(fl) + dx + dy
            glyf += d + b"\0" * (-len(d) % 4)
        loca.append(len(glyf))
    # cmap format 4
    cps = {}
    for c in order:
        if len(c) == 1:
            cps[ord(c)] = gid[c]
            if c.isalpha() and c.lower() != c and c.lower() not in gid:
                cps[ord(c.lower())] = gid[c]
    cps[0xA0] = gid[" "]
    keys = sorted(cps)
    segs = [(k, k, (cps[k] - k) & 0xFFFF) for k in keys] + [(0xFFFF, 0xFFFF, 1)]
    n = len(segs)
    sr = 2 ** int(math.log2(n)) * 2
    sub = struct.pack(">HHHH", n * 2, sr, int(math.log2(n)), n * 2 - sr)
    sub += b"".join(struct.pack(">H", s[1]) for s in segs) + b"\0\0" + b"".join(struct.pack(">H", s[0]) for s in segs)
    sub += b"".join(struct.pack(">H", s[2]) for s in segs) + b"\0\0" * n
    cmap = struct.pack(">HHHHI", 0, 1, 3, 1, 12) + struct.pack(">HHH", 4, len(sub) + 6, 0) + sub
    pairs = sorted((gid[a], gid[b], v) for (a, b), v in ((tuple(k), v) for k, v in KERN.items() if k[0] in gid and k[1] in gid) if v)
    m = len(pairs)
    ks = 2 ** int(math.log2(m)) * 6
    kern = struct.pack(">HHHHHHHHH", 0, 1, 0, 14 + 6 * m, 1, m, ks, int(math.log2(m)), m * 6 - ks)
    kern += b"".join(struct.pack(">HHh", *p) for p in pairs)
    bb = (min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), max(b[3] for b in boxes))
    asc, desc = (970, -256) if text else (860, -200)      # running text: the leading of its lines
    upm = 952 if text else UPM                 # ... set a little larger: its small letters as tall as those of the type before it
    adv_max = max(v[0] for v in G.values())
    ps = name.replace(" ", "") + "-" + style
    recs, strs = b"", b""
    names = {1: name, 2: style, 3: ps + " 1.0", 4: name + " " + style, 5: "Version 1.0", 6: ps}
    for k, v in names.items():
        e = v.encode("utf-16-be")
        recs += struct.pack(">HHHHHH", 3, 1, 0x409, k, len(e), len(strs))
        strs += e
    tables = {
        b"cmap": cmap, b"glyf": glyf, b"kern": kern, b"hmtx": hmtx,
        b"loca": b"".join(struct.pack(">I", o) for o in loca),
        b"head": struct.pack(">IIIIHHQQhhhhHHhhh", 0x10000, 0x10000, 0, 0x5F0F3CF5, 0x0B, upm, 0, 0, *bb, 0, 8, 2, 1, 0),
        b"hhea": struct.pack(">IhhhHhhhhhhhhhhhH", 0x10000, asc, desc, 0, adv_max, bb[0], 0, bb[2], 1, 0, 0, 0, 0, 0, 0, 0, len(order)),
        b"maxp": struct.pack(">IHHHHHHHHHHHHHH", 0x10000, len(order), max_pts, max_ctr, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0),
        b"name": struct.pack(">HHH", 0, len(names), 6 + 12 * len(names)) + recs + strs,
        b"post": struct.pack(">IIhhIIIII", 0x30000, 0, -100, 60, 0, 0, 0, 0, 0),
        b"OS/2": struct.pack(">HhHHHhhhhhhhhhhh10sIIII4sHHHhhhHHIIhhHHH", 4, 560, weight_class, 5, 0, 650, 600, 0, 75, 650, 600, 0, 350,
                             50, 300, 0, b"\0" * 10, 1, 0, 0, 0, b"4FLD", 0x40, 32, 0x2192, asc, desc, 0, max(900, asc), max(200, -desc), 1, 0, 505 if text else CAP, CAP, 0, 32, 1),
    }
    nt = len(tables)
    es = int(math.log2(nt))
    head = struct.pack(">IHHHH", 0x10000, nt, 2 ** es * 16, es, nt * 16 - 2 ** es * 16)
    off, dirs, body = 12 + 16 * nt, b"", b""

    def csum(b):
        b += b"\0" * (-len(b) % 4)
        return sum(struct.unpack(">%dI" % (len(b) // 4), b)) & 0xFFFFFFFF
    head_off = 0
    for tag in sorted(tables):
        t = tables[tag]
        if tag == b"head":
            head_off = off + len(body)
        dirs += tag + struct.pack(">III", csum(t), off + len(body), len(t))
        body += t + b"\0" * (-len(t) % 4)
    data = bytearray(head + dirs + body)
    struct.pack_into(">I", data, head_off + 8, (0xB1B0AFBA - csum(bytes(data))) & 0xFFFFFFFF)
    with open(path, "wb") as f:
        f.write(data)
    print("%s: %d glyphs, %d bytes" % (os.path.normpath(path), len(order), len(data)))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    build("Quarter Court", "Regular", 400, 78, os.path.join(OUT, "quarter_regular.ttf"))
    build("Quarter Court", "Bold", 700, 112, os.path.join(OUT, "quarter_bold.ttf"))
    build("Quarter Text", "Regular", 400, 82, os.path.join(OUT, "quarter_text.ttf"), True)
    build("Quarter Text", "Bold", 700, 102, os.path.join(OUT, "quarter_text_bold.ttf"), True)
