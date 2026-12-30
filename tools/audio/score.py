"""The written music of Fourfold: motifs, forms, harmony and melodies as plain data, plus the rules they are checked by.

One cell runs through everything, "the Four": four notes, one for each element, in the rhythm short-long-short-long.

    fifth below - home - step above - step below home          A  D  E  C   (the Quarter Court, title, ending)
                                                               E  A  Bb G   (the Cistern: the step above is dark)
                                                               B  E  F  D   (the Kiln Yard: dark, and its rhythm is the metre)

Notes are written per bar as "PITCH/LENGTH", lengths in the unit of the piece (beats, or eighths in 12/8); "-" rests, a
leading ' means tongued / re-bowed instead of slurred. check() is run by synth_music.py before anything is rendered.
"""
from __future__ import annotations

import re

NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def midi(name: str) -> int:
    m = re.fullmatch(r"([A-G])([#b]?)(-?\d)", name)
    return NAMES[m[1]] + {"#": 1, "b": -1, "": 0}[m[2]] + 12 * (int(m[3]) + 1)


def hz(name) -> float:
    return 440.0 * 2 ** (((midi(name) if isinstance(name, str) else name) - 69) / 12)


def parse(bars: list[str], unit_per_bar: float) -> list[tuple]:
    """[(start, length, midi, tongued)] in units from the top. Every bar has to add up."""
    out = []
    for b, text in enumerate(bars):
        at = 0.0
        for tok in text.split():
            nm, ln = tok.split("/")
            ln = float(ln)
            if nm != "-":
                out.append((b * unit_per_bar + at, ln, midi(nm.lstrip("'")), nm.startswith("'")))
            at += ln
        if abs(at - unit_per_bar) > 1e-6:
            raise SystemExit(f"score: bar {b + 1} has {at} of {unit_per_bar} units: {text}")
    return out


# chord name -> (bass, pad voicing, tones that sound at rest on it). Thirds are left out where the mode is open.
CHORDS = {
    "D": ("D2", ("D3", "A3", "E4"), "D E A F G"), "C": ("C2", ("C3", "G3", "D4"), "C D E G"),
    "G": ("G2", ("D3", "G3", "A3"), "G A D C B Bb"), "A": ("A2", ("E3", "A3", "D4"), "A C D E G"),
    "F": ("F2", ("C3", "F3", "G3"), "F G A C"), "Bb": ("Bb1", ("Bb2", "F3", "C4"), "Bb C D F"),
    "Em": ("E2", ("E3", "B3", "D4"), "E F# G B D"), "Dmaj": ("D2", ("D3", "A3", "F#4"), "D E F# A C"),
    "Gmaj": ("G2", ("D3", "G3", "B3"), "G A B D F#"), "Cadd": ("C2", ("C3", "G3", "E4"), "C D E G B A"),
    "Asus": ("A2", ("E3", "A3", "E4"), "A B D E"),
    # the Cistern, A phrygian
    "Ap": ("A1", ("E3", "A3", "C4"), "A C E Bb G"), "Bbp": ("Bb1", ("F3", "Bb3", "D4"), "Bb D F A C"),
    "Gp": ("G2", ("D3", "G3", "Bb3"), "G Bb D F A"), "Dp": ("D2", ("D3", "A3", "F4"), "D F A E C"),
    "Fp": ("F2", ("C3", "F3", "A3"), "F A C G E"), "Cp": ("C2", ("G3", "C4", "E4"), "C E G D"),
    # the Kiln Yard, E phrygian: seconds and tritones left standing (B over F, B over D) are its heat
    "Ek": ("E2", ("E3", "B3", "D4"), "E G B D A"), "Fk": ("F2", ("F3", "A3", "E4"), "F A C E G B"),
    "Dk": ("D2", ("D3", "A3", "F4"), "D F A B E C"), "Gk": ("G2", ("D3", "G3", "B3"), "G B D A C E"),
    "Ak": ("A2", ("E3", "A3", "C4"), "A C E G B D"), "Ck": ("C2", ("E3", "G3", "C4"), "C E G B D"),
}

# ---------------------------------------------------------------------------
# I. The Quarter Court. 90 BPM, 4/4, 40 bars in five sections of eight, D without a settled third.
# ---------------------------------------------------------------------------

COURT = {
    "bpm": 90, "unit_per_bar": 4, "beats_per_bar": 4, "bars": 40, "section_bars": 8, "room": "court",
    "harmony": "D D C C G G A A  D D F F C C G A  Bb Bb C C D D A A  G G Bb Bb F C D D  D D C C G A D D".split(),
    "lead": [     # bamboo flute
        "A4/.5 D5/1.5 E5/.5 C5/1.5", "D5/2.5 -/1.5", "G4/.5 C5/1.5 D5/.5 G4/1.5", "A4/3 -/1",
        "A4/.5 D5/1.5 E5/.5 G5/1.5", "'D5/2 C5/.5 A4/.5 G4/1", "'A4/.5 C5/.5 E5/1 D5/.5 C5/.5 A4/1", "A4/2 -/2",

        "A4/.5 D5/1.5 E5/.5 F5/1.5", "'E5/.5 D5/2.5 -/1", "C5/.5 F5/1.5 G5/.5 A5/1.5", "'G5/.5 F5/.5 C5/2 -/1",
        "E5/.5 G5/1.5 A5/.5 G5/1.5", "'E5/1 D5/.5 C5/.5 G4/2", "'G4/.5 A4/.5 C5/1 D5/.5 E5/.5 C5/1", "'E5/1.5 D5/.5 A4/2",

        "F5/3 G5/.5 F5/.5", "D5/2.5 C5/.5 Bb4/1", "'E5/3 F5/.5 E5/.5", "C5/2 G4/2",
        "'A4/.5 D5/1.5 E5/.5 F5/1.5", "'A5/2.5 G5/.5 F5/1", "'E5/1.5 D5/.5 C5/1 A4/1", "A4/3 -/1",

        "'D5/.5 G5/1.5 A5/.5 F5/1.5", "G5/1.5 -/2.5", "'F5/.5 Bb5/1.5 C6/.5 A5/1.5", "'Bb5/1 A5/.5 F5/1.5 -/1",
        "'C5/.5 F5/1.5 G5/.5 E5/1.5", "'G4/.5 C5/1.5 D5/.5 E5/1.5", "'F5/1 E5/.5 D5/.5 C5/.5 D5/1.5", "D5/3 -/1",

        "'D5/.5 A4/1.5 G4/.5 A4/1.5", "'C5/.5 D5/3 -/.5", "'E5/.5 C5/1.5 G4/.5 C5/1.5", "'D5/1 E5/1 G5/2",
        "'G5/.5 D5/1.5 C5/.5 D5/1.5", "'E5/.5 C5/.5 A4/1 E5/2", "'A4/.5 D5/.5 E5/2 C5/1", "D5/3.5 -/.5"],
    "alt": [      # plucked zither
        "D4/.5 E4/.5 A4/1 -/.5 G4/.5 E4/1", "D4/1.5 -/.5 A3/.5 D4/.5 E4/.5 G4/.5", "E4/1 C4/.5 G3/.5 C4/1 E4/.5 D4/.5",
        "C4/1 -/1 D4/.5 E4/.5 G4/.5 A4/.5", "G4/1.5 D4/.5 G4/.5 A4/.5 D4/1", "D4/.5 G4/.5 A4/.5 C5/.5 A4/1 G4/1",
        "E4/.5 A4/.5 C5/.5 A4/.5 E4/1 D4/.5 C4/.5", "A3/.5 D4/1.5 E4/.5 C4/1.5",

        "D4/1 -/.5 A4/.5 G4/.5 E4/.5 D4/1", "A3/.5 C4/.5 D4/1 E4/.5 D4/1.5", "F4/.5 C4/.5 F4/1 G4/.5 A4/.5 C5/1",
        "A4/1 G4/.5 F4/.5 C4/2", "E4/.5 G4/.5 C5/1 D5/.5 C5/.5 G4/1", "E4/1.5 D4/.5 C4/.5 D4/.5 E4/1",
        "D4/.5 G4/1 A4/.5 D5/.5 C5/.5 A4/1", "E4/.5 A4/1.5 C5/.5 A4/.5 E4/1",

        "Bb3/.5 F4/.5 Bb4/.5 C5/.5 D5/.5 C5/.5 Bb4/.5 F4/.5", "D4/.5 F4/.5 Bb4/1 F4/.5 D4/.5 C4/1",
        "C4/.5 G4/.5 C5/.5 D5/.5 E5/.5 D5/.5 C5/.5 G4/.5", "E4/.5 G4/.5 C5/1 G4/.5 E4/.5 D4/1",
        "D4/.5 A4/.5 D5/.5 E5/.5 F5/.5 E5/.5 D5/.5 A4/.5", "F4/.5 A4/.5 D5/1 A4/.5 F4/.5 E4/1",
        "A3/.5 E4/.5 A4/.5 C5/.5 D5/.5 C5/.5 A4/.5 E4/.5", "D4/.5 C4/.5 A3/1 E4/.5 D4/.5 A3/1",

        "-/1 D4/.25 G4/.75 A4/.5 F4/1.5", "G4/.5 D4/.5 G4/1 D5/.5 C5/.5 A4/1", "-/1 F4/.25 Bb4/.75 C5/.5 A4/1.5",
        "Bb4/.5 F4/.5 D4/1 F4/.5 G4/.5 Bb4/1", "C5/.5 A4/.5 F4/.5 C4/.5 F4/.5 G4/.5 A4/1",
        "G4/.5 E4/.5 C4/.5 G3/.5 C4/.5 D4/.5 E4/1", "D4/.5 A3/.5 D4/.5 F4/.5 G4/.5 A4/.5 C5/1", "D5/1 A4/.5 F4/.5 D4/2",

        "A3/.5 D4/1 E4/1 C4/.5 D4/1", "E4/.5 F4/.5 E4/.5 D4/.5 A3/2", "G3/.5 C4/1.5 D4/.5 E4/.5 G4/1",
        "E4/.5 D4/.5 C4/1 G4/.5 E4/.5 C4/1", "D4/.5 G4/.5 D5/1 C5/.5 A4/.5 G4/1", "A4/.5 E4/.5 C5/1 A4/.5 G4/.5 E4/1",
        "D4/.5 A4/.5 G4/.5 E4/.5 D4/.5 E4/.5 A4/1", "D4/1 A3/1 D4/2"],
}

# ---------------------------------------------------------------------------
# II. The Cistern. 72 BPM, 12/8 (units are eighths), 32 bars in four sections of eight, A phrygian.
# ---------------------------------------------------------------------------

CISTERN = {
    "bpm": 72, "unit_per_bar": 12, "beats_per_bar": 4, "bars": 32, "section_bars": 8, "room": "cistern",
    "harmony": "Ap Ap Bbp Ap Gp Ap Bbp Ap  Dp Dp Fp Fp Cp Gp Ap Ap  Bbp Bbp Fp Fp Gp Gp Ap Ap  Ap Gp Bbp Ap Dp Bbp Ap Ap".split(),
    "lead": [     # struck dulcimer
        "E4/1 A4/5 Bb4/1 G4/5", "A4/6 E4/3 G4/3", "F4/1 Bb4/5 C5/1 A4/5", "G4/3 F4/3 E4/6",
        "D4/1 G4/5 A4/1 F4/5", "E4/3 A4/2 Bb4/1 A4/6", "D5/3 C5/2 Bb4/1 F4/3 Bb4/3", "A4/5 G4/1 E4/6",

        "A4/1 D5/5 E5/1 C5/5", "D5/3 A4/3 F4/3 A4/3", "C5/1 F5/5 G5/1 E5/5", "F5/3 C5/3 A4/6",
        "E5/2 D5/1 C5/3 G4/3 C5/3", "D5/2 C5/1 Bb4/3 G4/6", "A4/1 Bb4/1 C5/1 E5/3 D5/2 C5/1 Bb4/3", "A4/9 -/3",

        "F4/3 Bb4/3 D5/3 F5/3", "E5/1 D5/5 C5/1 D5/5", "C5/3 A4/3 F4/3 C5/3", "Bb4/1 A4/5 G4/1 A4/5",
        "D5/3 Bb4/3 G4/3 D5/3", "C5/1 Bb4/5 A4/1 Bb4/5", "E5/1 C5/1 A4/1 E4/3 A4/3 C5/3", "Bb4/2 A4/1 G4/3 E4/6",

        "E5/1 A4/5 G4/1 Bb4/5", "D5/3 Bb4/2 A4/1 G4/6", "F5/1 Bb4/5 A4/1 D5/5", "C5/2 Bb4/1 A4/3 E4/3 A4/3",
        "A4/1 D5/2 F5/3 E5/1 D5/2 A4/3", "Bb4/3 D5/3 C5/1 Bb4/2 F4/3", "E4/1 A4/2 Bb4/3 G4/1 A4/5", "E4/3 G4/3 A4/6"],
    "alt": [      # viol, the darker voice
        "E3/3 A3/9", "C4/6 Bb3/3 A3/3", "Bb3/9 D4/3", "C4/3 A3/9", "'G3/6 Bb3/6", "A3/3 C4/3 E4/6", "'F4/6 D4/6", "E4/3 C4/3 A3/6",
        "'A3/3 D4/9", "F4/6 E4/3 D4/3", "'C4/9 A3/3", "'F4/3 G4/3 A4/6", "G4/6 E4/6", "'D4/3 Bb3/3 G3/6", "'E4/9 D4/3", "C4/3 Bb3/3 A3/6",
        "'D4/9 F4/3", "Bb3/6 D4/6", "'A3/9 C4/3", "F4/6 C4/6", "'Bb3/9 D4/3", "G4/6 D4/6", "'C4/3 E4/3 A4/6", "G4/3 E4/3 C4/6",
        "'E3/1 A3/11", "'Bb3/6 G3/3 D4/3", "F4/9 D4/3", "'E4/6 C4/6", "'A3/1 D4/5 E4/1 C4/5", "D4/6 F4/3 D4/3", "'E4/3 C4/3 Bb3/6", "A3/12"],
}

# ---------------------------------------------------------------------------
# III. The Kiln Yard. 112.5 BPM, 10/8 (units are eighths), 40 bars in five sections of eight, E phrygian.
# The bar limps: 2+3+2+3, which is the short-long-short-long of the Four itself (B E F D in bar 3). The middle section
# leans the other way, 3+3+2+2, in long notes. The tune is a hammer on one note, a step up, and a walk down to the F over E.
# Five quarters of 112.5 a minute make a bar of 117600 samples, and the loop as long as the other courts'.
# ---------------------------------------------------------------------------

KILN = {
    "bpm": 112.5, "unit_per_bar": 10, "beats_per_bar": 5, "bars": 40, "section_bars": 8, "room": "kiln", "strong": (0, 5),
    "harmony": "Ek Ek Dk Fk Gk Ck Fk Ek  Ak Gk Fk Ek Ak Dk Fk Ek  Ck Gk Fk Dk Ck Ak Dk Ek  "
               "Dk Ek Fk Dk Dk Gk Ck Ek  Fk Ck Ak Fk Gk Dk Fk Ek".split(),
    "lead": [     # reed pipe
        "'B4/2 'B4/3 C5/2 B4/3", "'A4/2 B4/3 G4/5", "'B4/2 E5/3 F5/2 D5/3", "C5/2 A4/3 B4/4.5 -/.5",
        "'B4/2 'B4/3 C5/2 D5/3", "'E5/2 D5/3 C5/2 B4/3", "'A4/2 C5/1 B4/2 A4/2 G4/3", "'F4/2 D4/3 E4/4 -/1",

        "'E5/3 D5/2 C5/3 A4/2", "'B4/2 C5/1 D5/2 B4/4.5 -/.5", "'C5/3 B4/2 A4/3 F4/2", "'G4/2 A4/1 B4/2 G4/3 -/2",
        "'A4/2 C5/3 E5/2 G5/3", "'F5/2 E5/3 D5/2 C5/3", "'D5/1 C5/1 B4/3 C5/2 A4/3", "B4/7 -/3",

        "'E4/5 G4/5", "'B4/7 A4/2.5 -/.5", "'F4/5 A4/5", "'C5/7 B4/2.5 -/.5",
        "'G4/5 C5/5", "'E5/7 D5/2.5 -/.5", "'C5/3 B4/2 A4/3 F4/2", "E4/8 -/2",

        "'B4/2 E5/3 F5/2 D5/3", "E5/4 -/6", "'C5/2 F5/3 G5/2 E5/3", "F5/5 -/5",
        "'D5/1 E5/1 F5/3 E5/2 D5/3", "'B4/1 C5/1 D5/3 C5/2 B4/3", "'G5/2 F5/3 E5/2 C5/3", "'D5/1 E5/1 D5/1 C5/2 B4/4 -/1",

        "'E5/2 'E5/3 F5/2 E5/3", "'D5/2 E5/3 C5/4.5 -/.5", "'E4/2 A4/3 B4/2 G4/3", "F4/2 A4/3 B4/4.5 -/.5",
        "'B4/2 'B4/3 C5/1 D5/1 E5/3", "'F5/3 E5/2 D5/3 C5/2", "'B4/2 A4/1 C5/2 A4/2 F4/3", "'G4/1 F4/1 D4/3 E4/4 -/1"],
    "alt": [      # skin-bellied lute, struck in pairs, with metal tongues on its long notes
        "E4/.5 'E4/.5 G4/1 E4/1 D4/2 A3/2 D4/1 E4/2", "E4/2 D4/1 B3/2 E4/.5 'E4/.5 G4/1 B4/1 G4/2",
        "A3/2 D4/3 F4/1 D4/1 A3/3", "C4/2 F4/2 C4/1 F4/.5 'F4/.5 A4/1 C5/1 A4/1 F4/1",
        "G3/.5 'G3/.5 B3/1 D4/1 G4/2 E4/2 D4/1 B3/2", "C4/2 G4/3 E4/2 G4/1 E4/2",
        "F4/.5 'F4/.5 A4/1 F4/1 D4/2 F4/2 E4/1 C4/2", "-/2 G3/1 A3/2 B3/1 E4/1 G4/1 A4/1 G4/1",

        "A3/1 E4/1 A4/1 E4/2 A3/1 C4/1 E4/1 C4/2", "B3/2 G4/1 D4/2 G4/.5 'G4/.5 A4/1 B4/1 G4/1 D4/1",
        "F3/1 C4/1 F4/1 D4/2 C4/1 F4/1 C4/1 A3/2", "E4/2 D4/1 E4/2 B3/1 D4/1 E4/1 G4/.5 A4/.5 B4/1",
        "C4/2 A3/3 E4/2 C4/3", "A3/1 D4/1 F4/1 D4/2 F4/1 A4/1 F4/1 D4/2",
        "A3/.5 'A3/.5 C4/1 G4/3 F4/2 C4/3", "B3/1 E4/1 G4/1 E4/2 D4/1 E4/1 B3/.5 'B3/.5 D4/1 E4/1",

        "C4/3 G4/3 E4/2 D4/2", "D4/3 G4/3 D4/2 B3/2", "A3/3 C4/3 F4/2 C4/2", "A3/3 F4/3 D4/2 F4/2",
        "E4/3 G4/3 C4/2 E4/2", "C4/3 A4/3 G4/2 A4/2", "F4/3 D4/2 F4/3 A3/2", "G3/2 B3/1 D4/2 E4/1 G4/1 A4/1 B4/2",

        "D4/1 F4/1 A4/3 D4/1 F4/1 A4/3", "-/5 B3/1 E4/1.5 F4/1 D4/1.5", "A3/1 C4/1 F4/3 A3/1 C4/1 A4/3", "-/5 A3/1 D4/1.5 E4/1 C4/1.5",
        "D4/.5 'D4/.5 F4/1 A4/3 A4/.5 G4/.5 F4/1 D4/3", "G3/.5 'G3/.5 B3/1 G4/3 E4/.5 D4/.5 E4/1 G4/3",
        "E4/.5 'E4/.5 G4/1 C5/3 G4/.5 E4/.5 C4/1 E4/3", "B3/2 E4/1 A4/2 G4/.5 'G4/.5 E4/1 D4/1 B3/2",

        "A3/.5 'A3/.5 C4/1 A3/1 G3/2 C4/2 A3/1 C4/2", "G4/2 E4/1 C4/2 E4/.5 'E4/.5 G4/1 C5/1 G4/2",
        "C4/2 E4/3 G4/1 E4/1 C4/3", "A3/2 F3/3 A3/.5 'A3/.5 C4/1 D4/1 F4/2",
        "G3/.5 'G3/.5 D4/1 B3/1 G4/2 E4/1 B3/1 G4/3", "D4/1 A4/1 F4/1 A4/2 D4/1 F4/1 A4/1 E4/2",
        "F4/2 C4/1 A3/2 C4/1 F4/1 C4/3", "E3/2 B3/3 E4/.5 'E4/.5 G4/1 B4/1 A4/.5 F4/.5 D4/1"],
}

# ---------------------------------------------------------------------------
# IV. Title and menus. 60 BPM, 4/4, 20 bars; the same cell in D with a major third and a lowered seventh.
# ---------------------------------------------------------------------------

THEME = {
    "bpm": 60, "unit_per_bar": 4, "beats_per_bar": 4, "bars": 20, "section_bars": 4, "room": "hall",
    "harmony": "Dmaj Dmaj Cadd Cadd Gmaj Gmaj Dmaj Dmaj  Em Em Gmaj Gmaj Cadd Cadd Asus Asus  Cadd Gmaj Dmaj Dmaj".split(),
    "lead": [     # flute
        "A4/.5 D5/2.5 E5/1", "C5/.5 D5/2.5 -/1", "G4/.5 C5/2.5 D5/1", "E5/3 -/1",
        "D5/.5 G5/2 F#5/.5 D5/1", "'B4/1 D5/2 -/1", "A4/.5 D5/1.5 E5/.5 C5/1.5", "D5/3 -/1",
        "B4/1 E5/2 F#5/1", "'G5/1.5 F#5/.5 E5/1 -/1", "D5/.5 G5/1.5 A5/.5 F#5/1.5", "G5/1 D5/2 -/1",
        "E5/1.5 D5/.5 C5/1 G4/1", "'C5/1 D5/1 E5/1 -/1", "E5/.5 A4/2 B4/.5 D5/1", "E5/2.5 -/1.5",
        "'C5/.5 G4/2 A4/.5 C5/1", "'B4/1 D5/2 -/1", "A4/.5 D5/1 E5/1 C5/1.5", "D5/3.5 -/.5"],
}

# ---------------------------------------------------------------------------
# V. The ending. 72 BPM, 16 bars and a long last chord; every instrument of the game says the cell once, then together.
# ---------------------------------------------------------------------------

ENDING = {
    "bpm": 72, "unit_per_bar": 4, "beats_per_bar": 4, "bars": 16, "section_bars": 4, "room": "hall", "tail_s": 4.6,
    "harmony": "D D C C  G G A A  Bb C D D  G A D D".split(),
    "lead": [
        "A4/.5 D5/1.5 E5/.5 C5/1.5", "D5/3 -/1", "G4/.5 C5/1.5 D5/.5 E5/1.5", "G4/3 -/1",
        "D5/.5 G5/1.5 A5/.5 G5/1.5", "'D5/2 C5/1 A4/1", "E5/.5 A5/1.5 G5/.5 E5/1.5", "'D5/.5 C5/.5 A4/2 -/1",
        "F5/1.5 G5/.5 F5/.5 D5/1.5", "'E5/1.5 F5/.5 E5/.5 C5/1.5", "'A5/1.5 G5/.5 F5/1 E5/1", "D5/3 -/1",
        "D5/.5 G5/1.5 A5/.5 C6/1.5", "'A5/1.5 G5/.5 E5/2", "'A4/.5 D5/1.5 E5/.5 C5/1.5", "D5/4"],
}

PIECES = {"court": COURT, "cistern": CISTERN, "kiln": KILN, "theme": THEME, "ending": ENDING}
CELL_STEPS = {(5, 2, -4), (5, 1, -3), (5, 2, -2), (5, 2, -3)}     # semitone steps of the Four in the modes used


# ---------------------------------------------------------------------------
# rules
# ---------------------------------------------------------------------------


def states_cell(notes) -> int:
    """How often the four-note cell appears (its steps, in the short-long-short-long rhythm or an augmentation of it)."""
    n = 0
    for i in range(len(notes) - 3):
        q = notes[i:i + 4]
        steps = tuple(q[k + 1][2] - q[k][2] for k in range(3))
        if steps in CELL_STEPS and q[0][1] < q[1][1] and q[2][1] < q[3][1]:
            n += 1
    return n


def check(name: str, p: dict) -> dict:
    """Raises on a broken rule, returns what was measured. Rules: every bar adds up; no two-bar phrase of a leading voice
    comes back exactly; long and strong notes belong to the harmony; a leap wider than a fifth is answered by a step or a
    smaller move back; ranges stay playable; the two leading voices do not grind (minor seconds held on a beat)."""
    upb, bars = p["unit_per_bar"], p["bars"]
    if len(p["harmony"]) != bars:
        raise SystemExit(f"{name}: {len(p['harmony'])} chords for {bars} bars")
    beat = upb / p["beats_per_bar"]
    out = {"bars": bars, "seconds": round(bars * p["beats_per_bar"] * 60 / p["bpm"], 2)}
    pc_of = {k: {midi(t + "4") % 12 for t in v[2].split()} for k, v in CHORDS.items()}
    lines = {}
    for part in ("lead", "alt"):
        if part not in p:
            continue
        if len(p[part]) != bars:
            raise SystemExit(f"{name}.{part}: {len(p[part])} bars, wanted {bars}")
        notes = parse(p[part], upb)
        lines[part] = notes
        # 1. nothing comes back exactly
        cells = {}
        for b in range(bars):
            two = tuple((round(a - b * upb, 3), d, m) for a, d, m, _ in notes if b * upb <= a < (b + 2) * upb)
            if two in cells:
                raise SystemExit(f"{name}.{part}: bars {b + 1}-{b + 2} repeat bars {cells[two] + 1}-{cells[two] + 2}")
            cells[two] = b
        # 2. harmony
        odd = 0
        for a, d, m, _ in notes:
            strong = (a % upb) in p.get("strong", (0, 2 * beat))
            if (strong and d >= beat * 0.75) or d >= 1.4 * beat:
                if m % 12 not in pc_of[p["harmony"][int(a // upb)]]:
                    odd += 1
        # 3. leaps
        wild = 0
        for x, y, z in zip(notes, notes[1:], notes[2:]):
            s1, s2 = y[2] - x[2], z[2] - y[2]
            if abs(s1) > 12 or (abs(s1) > 7 and s1 * s2 > 0 and abs(s2) > 4):
                wild += 1
        steps = [abs(b[2] - a[2]) for a, b in zip(notes, notes[1:])]
        out[part] = {"notes": len(notes), "range": [min(n[2] for n in notes), max(n[2] for n in notes)],
                     "per_beat": round(len(notes) / (bars * p["beats_per_bar"]), 2), "off_chord": odd, "wild_leaps": wild,
                     "stepwise": round(sum(s <= 2 for s in steps) / max(len(steps), 1), 2), "cell": states_cell(notes)}
        if odd > 0.06 * len(notes) or wild:
            raise SystemExit(f"{name}.{part}: {odd} strong notes outside the chord, {wild} wild leaps")
    if len(lines) == 2:
        rub = 0
        for a, d, m, _ in lines["lead"]:
            for a2, d2, m2, _ in lines["alt"]:
                over = min(a + d, a2 + d2) - max(a, a2)
                if over >= 0.7 * beat and abs(m - m2) % 12 in (1, 11):
                    rub += 1
        out["rubs"] = rub
        if rub > 6:
            raise SystemExit(f"{name}: lead and alt grind {rub} times")
    if out["lead"]["cell"] < 2:
        raise SystemExit(f"{name}: the motif is not heard")
    return out


if __name__ == "__main__":
    for nm, piece in PIECES.items():
        print(nm, check(nm, piece))
