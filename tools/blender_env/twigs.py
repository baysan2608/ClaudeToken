"""Where every picture lies on the leaf sheet (game/assets/textures/foliage.png, 1024 x 1024), shared by build_twigs.py, which renders it, and
by grow.py and plants.py, which cut cards from it.

Left edge: two barks, 64 x 512 each, for trunks and branches. Beside them 5 x 5 cells of 192 px, each a sprig of about 0.45 m that grows up from the
middle of its lower edge (creepers hang down from the middle of the upper one). Bottom: a band of 64 px with low tufts for copings.
Channels: R, G = red and green of the colour, B = how much light a leaf lets through (0: wood), A = cut-out. env_foliage makes the blue again."""

SIZE = 1024
CELL = 192
BARK = 64
SPECIES = {      # pictures by species: cells counted along the rows
    "pine": (0, 1, 2, 3, 4), "olive": (5, 6, 7, 8, 9), "cypress": (10, 11, 12, 13), "laurel": (15, 16, 17, 18), "dead": (14, 19),
    "ivy": (20, 21, 22), "ivy_end": (23,), "ivy_bare": (24,)}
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
