"""Where everything lies on the sheet of the town (game/assets/textures/far_town.png, 1024 x 1024): shared by build_town.py, which paints and renders it, and
by town.py, which builds houses from it.

Bands that repeat sideways every 12.8 m (80 px a metre): lime render with what fell off it, rubble masonry, trims of dressed stone, timber, roof slabs, a row of plain
stuffs and, in its second half, 6.4 m of smoked kiln brick (town.bricks lays it to and fro). Below them doors and windows at 96 px a metre, modelled and rendered with Cycles as they look behind the opening in the wall.
Alpha: how brightly a room behind a window glows when a lamp burns in it."""

SIZE = 1024
LONG = 12.8
BANDS = {      # first row, rows, metres high
    "render": (0, 256, 3.2), "rubble": (256, 192, 2.4), "trim": (448, 48, 0.6), "timber": (496, 16, 0.2), "roof": (512, 64, 0.8), "stuff": (576, 64, 0.8), "brick": (576, 64, 0.8)}
BRICK = 6.4         # m of brick, from the middle of its row on
STUFF = ("void", "canvas", "metal", "clay", "lime", "straw", "iron", "earth")      # 64 px each, in the first half of their row
Y0, PPM = 640, 96
OPENINGS = {}      # name: (x, y, w, h) in pixels


FIRE = (0.23, 0.20)      # half width of the hole in the picture "fire", and its sill above the picture's lower edge (m)


def _lay():
    for y, row in ((Y0 + 2, (("gate", 2.0, 2.3), ("door", 1.0, 2.1), ("door_blue", 1.0, 2.1), ("door_open", 1.0, 2.1), ("arch", 1.3, 1.9), ("arch_shut", 1.3, 1.9), ("hatch", 0.8, 0.9), ("leaf", 0.45, 1.3), ("leaf_blue", 0.45, 1.3))),
                   (Y0 + 2 + 228, (("window", 0.9, 1.3), ("window_curtain", 0.9, 1.3), ("window_half", 0.9, 1.3), ("window_half_blue", 0.9, 1.3), ("window_shut", 0.9, 1.3), ("window_shut_blue", 0.9, 1.3), ("window_lattice", 0.9, 1.3), ("window_small", 0.6, 0.7), ("window_bars", 0.6, 0.7), ("fire", 1.04, 1.28)))):
        x = 4
        for nm, w, h in row:
            OPENINGS[nm] = (x, y, round(w * PPM), round(h * PPM)); x += round(w * PPM) + 10
        assert x < SIZE, x


_lay()


def metres(nm):
    return OPENINGS[nm][2] / PPM, OPENINGS[nm][3] / PPM


def opening(nm):
    x, y, w, h = OPENINGS[nm]
    return (x + 0.7) / SIZE, (y + 0.7) / SIZE, (x + w - 0.7) / SIZE, (y + h - 0.7) / SIZE


def stuff(nm):
    x = STUFF.index(nm) * 64 + 8
    return x / SIZE, (BANDS["stuff"][0] + 8) / SIZE, (x + 48) / SIZE, (BANDS["stuff"][0] + 56) / SIZE
