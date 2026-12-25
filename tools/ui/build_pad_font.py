#!/usr/bin/env python3
"""Builds the controller prompts as a small font (game/ui/art/pad_glyphs.ttf): neutral outline shapes that sit inside any
sentence. Original drawings, no maker's marks. Standard library only; uses the outline writer and the capitals of
build_ui_font.py.

    python3 tools/ui/build_pad_font.py

Code points (kept in step with game/ui/pads.gd): 0xE000 + family * 16 + button, with families unknown, Xbox,
PlayStation, Nintendo and buttons south, east, west, north, left bumper, right bumper, right trigger, start;
0xE060 d-pad, 0xE061 left stick, 0xE062 right stick.
"""
import os

import build_ui_font as q

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "ui", "art", "pad_glyphs.ttf")
MID = 350                     # the middle of a capital: every prompt is centred on it
R = 445                       # radius of a face button
SIDE = 45                     # air beside a prompt
RIM = 62
LINE = 92
LETTERS = q.glyphs(140)

# positions: south, east, west, north
FACES = {1: ["A", "B", "X", "Y"], 2: ["cross", "circle", "square", "triangle"], 3: ["B", "A", "Y", "X"]}
SHOULDERS = {0: ["LB", "RB", "RT"], 1: ["LB", "RB", "RT"], 2: ["L1", "R1", "R2"], 3: ["L", "R", "ZR"]}
SPOTS = [(0, -1), (1, 0), (-1, 0), (0, 1)]


def circle(cx, cy, r):
    return q.arc(cx, cy, r, r, 0, 355)


def letters(p, text, cx, size):
    """Capitals `size` units high, centred on (cx, MID)."""
    k = size / q.CAP
    wide = sum(LETTERS[c][0] for c in text) * k
    x = cx - wide / 2
    for c in text:
        adv, contours = LETTERS[c]
        for con in contours:
            p.contours.append([(round(x + px * k), round(MID - size / 2 + py * k)) for px, py in con])
        x += adv * k


def shape(p, name, cx):
    a = 185
    if name == "cross":
        p.stroke((cx - a, MID - a), (cx + a, MID + a), w=LINE)
        p.stroke((cx - a, MID + a), (cx + a, MID - a), w=LINE)
    elif name == "circle":
        p.stroke(circle(cx, MID, 205), closed=True, w=LINE)
    elif name == "square":
        p.stroke((cx - a, MID - a), (cx + a, MID - a), (cx + a, MID + a), (cx - a, MID + a), closed=True, w=LINE)
    else:
        p.stroke((cx - 235, MID - 130), (cx + 235, MID - 130), (cx, MID + 235), closed=True, w=LINE)


def face(label=None, spot=-1):
    """A round button: a letter or a shape inside, or (unknown pad) where it lies among the four."""
    p = q.Pen(LINE)
    cx = SIDE + R
    if spot < 0:
        p.stroke(circle(cx, MID, R - RIM / 2), closed=True, w=RIM)
        if len(label) == 1:
            letters(p, label, cx, 500)
        else:
            shape(p, label, cx)
    else:
        for i, (dx, dy) in enumerate(SPOTS):
            x, y = cx + dx * 285, MID + dy * 285
            if i == spot:
                p._add(circle(x, y, 180))
            else:
                p.stroke(circle(x, y, 135), closed=True, w=RIM)
    return (2 * (R + SIDE), p.contours)


def pill(width, contents):
    p = q.Pen(LINE)
    x0, x1, y0, y1, r = SIDE + RIM / 2, SIDE + width - RIM / 2, MID - 385, MID + 385, 220
    p.stroke(q.arc(x1 - r, y1 - r, r, r, 90, 0), q.arc(x1 - r, y0 + r, r, r, 0, -90),
             q.arc(x0 + r, y0 + r, r, r, 270, 180), q.arc(x0 + r, y1 - r, r, r, 180, 90), closed=True, w=RIM)
    contents(p, SIDE + width / 2)
    return (width + 2 * SIDE, p.contours)


def start(family):
    def draw(p, cx):
        if family == 3:       # a plus
            p.stroke((cx - 210, MID), (cx + 210, MID), w=LINE)
            p.stroke((cx, MID - 210), (cx, MID + 210), w=LINE)
        else:                 # three lines
            for dy in (-150, 0, 150):
                p.stroke((cx - 200, MID + dy), (cx + 200, MID + dy), w=70)
    return pill(880, draw)


def dpad():
    p = q.Pen(LINE)
    cx, a, b = SIDE + R, 150, R - 10
    pts = [(-a, b), (a, b), (a, a), (b, a), (b, -a), (a, -a), (a, -b), (-a, -b), (-a, -a), (-b, -a), (-b, a), (-a, a)]
    p.stroke(*[(cx + x, MID + y) for x, y in pts], closed=True, w=RIM)
    return (2 * (R + SIDE), p.contours)


def stick(letter):
    p = q.Pen(LINE)
    cx = SIDE + R
    p.stroke(circle(cx, MID, R - RIM / 2), closed=True, w=RIM)
    p.stroke(circle(cx, MID, 300), closed=True, w=RIM * 0.8)
    letters(p, letter, cx, 330)
    return (2 * (R + SIDE), p.contours)


def pad_glyphs(_stroke):
    G = {" ": (260, []), ".notdef": (400, [])}
    for family in range(4):
        base = 0xE000 + family * 16
        for i in range(4):
            G[chr(base + i)] = face(spot=i) if family == 0 else face(FACES[family][i])
        for i, name in enumerate(SHOULDERS[family]):
            G[chr(base + 4 + i)] = pill(1140, lambda p, cx, name=name: letters(p, name, cx, 500))
        G[chr(base + 7)] = start(family)
    G[chr(0xE060)] = dpad()
    G[chr(0xE061)] = stick("L")
    G[chr(0xE062)] = stick("R")
    return G


if __name__ == "__main__":
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    q.glyphs = pad_glyphs
    q.KERN = {"\ue000\ue000": -1}       # the writer wants a pair; these two never stand together
    q.build("Fourfold Pad", "Regular", 400, 0, OUT)
