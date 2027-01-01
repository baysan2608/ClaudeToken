"""Where every picture lies on the leaf sheet (game/assets/textures/foliage.png, 1024 x 1024), shared by build_twigs.py, which renders it, and
by grow.py and plants.py, which cut cards from it.

Left edge: two barks, 64 x 512 each, for trunks and branches. Beside them 5 x 5 cells of 192 px, each a sprig of about 0.45 m that grows up from the
middle of its lower edge (creepers hang down from the middle of the upper one); the pictures for trees show a whole bough of 0.9 m. Bottom: a band of 64 px with low tufts for copings.
Between the slim cypress and the dead twig there is room for a patch of torn soil (SOIL), for what hangs between the roots of a fallen tree (wild_trees.py).
Channels: R, G = red and green of the colour, B = how much light a leaf lets through (0: wood), A = cut-out. env_foliage makes the blue again."""

SIZE = 1024
CELL = 192
BARK = 64
SPECIES = {      # pictures by species: cells counted along the rows
    "pine": (0, 1, 2, 3, 4), "olive": (5, 6, 7, 8, 9), "cypress": (10, 11, 12, 13), "laurel": (15, 16, 17), "bough": (18, 19), "dead": (14,),
    "ivy": (20, 21, 22), "ivy_end": (23,), "ivy_bare": (24,)}
SOIL = (788, 396, 870, 564)      # texels: left, top, right, bottom
PAD = 0.012      # of a cell: room for the mip-maps


def cell(i):
    """UV corners (x0, y0, x1, y1) of a cell, y downwards."""
    x, y = BARK + (i % 5) * CELL, (i // 5) * CELL
    p = PAD * CELL
    return (x + p) / SIZE, (y + p) / SIZE, (x + CELL - p) / SIZE, (y + CELL - p) / SIZE


def tuft(i):
    """One of five low tufts, 192 x 64."""
    x = BARK + (i % 5) * CELL
    return (x + 2) / SIZE, (5 * CELL + 2) / SIZE, (x + CELL - 2) / SIZE, (SIZE - 1) / SIZE


def bark(kind):
    """0: plated bark of a pine, 1: furrowed grey bark."""
    return 2 / SIZE, (kind * 512 + 2) / SIZE, (BARK - 2) / SIZE, (kind * 512 + 510) / SIZE


def soil():
    """Corners of the patch of soil: 136 texels a metre, as the barks."""
    return tuple(v / SIZE for v in SOIL)


_cut = {}


def cut(i):
    """A cell without its empty margins: (uv corners, left, right, top, bottom), the last four in units of a cell, x from the root of the sprig."""
    if not _cut:
        import os
        import numpy as np
        from PIL import Image
        a = np.asarray(Image.open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "assets", "textures", "foliage.png")))[..., 3] > 60
        a[SOIL[1]:SOIL[3], SOIL[0]:SOIL[2]] = False
        for j in range(25):
            x, y = BARK + (j % 5) * CELL, (j // 5) * CELL
            c = a[y:y + CELL, x:x + CELL]
            u, v = np.nonzero(c.any(0))[0], np.nonzero(c.any(1))[0]
            l, r, t, b = max(u[0] - 2, 1), min(u[-1] + 3, CELL - 1), max(v[0] - 2, 1), min(v[-1] + 1, CELL - 1)
            _cut[j] = ((x + l) / SIZE, (y + t) / SIZE, (x + r) / SIZE, (y + b) / SIZE), l / CELL - 0.5, r / CELL - 0.5, 1 - t / CELL, 1 - b / CELL
    return _cut[i]
