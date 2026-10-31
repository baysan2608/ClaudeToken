"""Art-directed images (made by art.py into src/img/) and catalogue image helpers (spec §5, F13).

ART: name -> (crop width, crop height, export widths). Files are src/img/{name}-{w}.webp.
Boxes and widths follow spec §5; art.py writes exactly these names and widths (and asserts the crop sizes).
The one treatment (white balance, grade) lives here so art.py and preview.py share it.
"""
import html
import json

from . import config as C
from .config import ROOT

e = lambda s: html.escape(str(s), quote=True)

ART = {
    "hero-desktop": (1493, 1866, (640, 1000)),
    "hero-phone": (1390, 1390, (480, 800)),
    "tile-camisoles": (600, 800, (600,)),
    "tile-tank-tops": (600, 760, (600,)),      # top 40px dropped: the chin sat in the corner (faces out, §5 rule 6)
    "tile-short-sleeve": (600, 800, (600,)),
    "tile-long-sleeve": (600, 760, (600,)),    # top 40px dropped: chin and lip at the top edge
    "tile-bodysuits": (574, 765, (574,)),
    "tile-cardigans": (600, 800, (600,)),
    "tile-leggings": (574, 765, (574,)),
    "story-knit": (600, 600, (600,)),
    "story-lace-40": (470, 470, (470,)),
    "story-weave": (730, 730, (730,)),
    "bags-feature": (1493, 1866, (640, 1100)),
    "jewel-lead": (1480, 1850, (640, 1100)),
    "jewel-pearls": (600, 600, (600,)),
    "jewel-pendant": (500, 500, (500,)),
    "about-hands": (1577, 786, (920,)),
}


def art_src(name, w=None):
    return f"/assets/img/{name}-{w or ART[name][2][-1]}.webp"


def art(name, alt, sizes, eager=False, cls=""):
    """<img> for an art-directed crop. eager=True marks the LCP image (fetchpriority high)."""
    cw, ch, ws = ART[name]
    srcset = ", ".join(f"{art_src(name, x)} {x}w" for x in ws)
    load = 'fetchpriority="high" loading="eager"' if eager else 'loading="lazy"'
    c = f' class="{cls}"' if cls else ""
    return (f'<img src="{art_src(name)}" srcset="{srcset}" sizes="{sizes}" width="{ws[-1]}" height="{round(ws[-1] * ch / cw)}" '
            f'alt="{e(alt)}" {load} decoding="async"{c}>')


def art_preload(name, sizes):
    """(href, imagesrcset, imagesizes) for page(preload=...)."""
    ws = ART[name][2]
    return art_src(name), ", ".join(f"{art_src(name, x)} {x}w" for x in ws), sizes


# --------------------------------------------------------------------------- the one treatment (§5)

PAPER = (240, 239, 235)   # her page background #f0efeb: output white of every photo
CARD = (234, 233, 229)    # #eae9e5: output white of packshots, so they sit on --card
INK = (30, 27, 24)        # warm near-black: output black
WB_TARGET = (236, 233, 228)


def white_balance(im, patch, target=WB_TARGET):
    """Scale each channel so a known-neutral patch (l,t,r,b in im's pixels) lands on a warm neutral, keeping its luma."""
    from PIL import Image, ImageStat
    m = ImageStat.Stat(im.crop(patch)).mean
    y = 0.299 * m[0] + 0.587 * m[1] + 0.114 * m[2]
    ty = 0.299 * target[0] + 0.587 * target[1] + 0.114 * target[2]
    gains = [y * target[c] / ty / max(m[c], 1e-3) for c in range(3)]
    return Image.merge("RGB", [im.getchannel(c).point([min(255, round(v * gains[c])) for v in range(256)]) for c in range(3)])


def _levels(lo, hi, gamma=0.97):
    return [round(lo + (hi - lo) * (v / 255) ** gamma) for v in range(256)]


def grade(im, paper=PAPER):
    """Saturation .88, then per-channel output levels: white -> paper, black -> INK, gamma .97. Returns RGB."""
    from PIL import Image, ImageEnhance
    im = ImageEnhance.Color(im.convert("RGB")).enhance(0.88)
    return Image.merge("RGB", [im.getchannel(c).point(_levels(INK[c], paper[c])) for c in range(3)])


# --------------------------------------------------------------------------- catalogue bars (data/bars.json)

_BARS = None


def bars():
    """{(handle, image index): {"cat", "file", "size": [w,h], "bars": [...], "box": [l,t,r,b]}} from data/bars.json."""
    global _BARS
    if _BARS is None:
        _BARS = {}
        for cat, handle, idx, file, size, bar, box in json.loads((ROOT / "data/bars.json").read_text()):
            _BARS[(handle, idx)] = {"cat": cat, "file": file, "size": size, "bars": bar, "box": box}
    return _BARS


def bars_by_file():
    """{CDN file name ("87.png", "1S125N.jpg"): entry} for the preview's catalogue pass (file names are unique)."""
    return {b["file"]: b for b in bars().values()}


def _sides(b):
    """{"L": (px, kind)} from bar labels such as "L112px taupe/grey #a59b91"."""
    out = {}
    for s in b["bars"]:
        head, kind = s.split(" ", 1)
        out[head[0]] = (int(head[1:-2]), kind.split(" #")[0])
    return out


def is_packshot(b):
    """Packshot = a handbag, or a product on white with white bars on all four sides (§5)."""
    sides = _sides(b)
    return b["cat"] == "handbags" or (len(sides) == 4 and all(k == "white" for _, k in sides.values()))


_FRAME = 5 / 4   # card and PDP frames are 4:5 (height / width)
_CROP = 1.3937   # .crop-x / .crop-y scale in 15-card.css (800 / 574)


def _visible(w, h, cls):
    """Source rectangle (l,t,r,b) a 4:5 object-fit:cover frame shows for a w x h image with the given crop class."""
    bw, bh, ox, oy = 1.0, _FRAME, 0.0, 0.0
    if cls == "crop-x":
        bw, ox = _CROP, -(_CROP - 1) / 2
    elif cls == "crop-y":
        bh = _CROP * _FRAME
        oy = -(bh - _FRAME) / 2
    s = max(bw / w, bh / h)
    x0, y0 = ox + (bw - w * s) / 2, oy + (bh - h * s) / 2
    return max(0.0, -x0 / s), max(0.0, -y0 / s), min(w, (1 - x0) / s), min(h, (_FRAME - y0) / s)


def _bar_share(v, box):
    inter = max(0, min(v[2], box[2]) - max(v[0], box[0])) * max(0, min(v[3], box[3]) - max(v[1], box[1]))
    return 1 - inter / ((v[2] - v[0]) * (v[3] - v[1]))


def frame_cls(p, idx=0):
    """Production fallback class for a card/PDP frame of image idx (spec §5): "crop-x" (side bars), "crop-y"
    (top/bottom bars), "packshot" (handbags, or white bars on all four sides) or "". Bars that the 4:5 cover crop
    already hides get no class; a product on white whose white bars would show (only some sides) is also set as a
    packshot, so no pure-white band reaches a frame. The preview's images are pre-cropped and graded: always ""."""
    if C.PREVIEW:
        return ""
    b = bars().get((p["handle"], idx))
    if not b:
        return "packshot" if p.get("cat") == "handbags" else ""
    if is_packshot(b):
        return "packshot"
    sides = _sides(b)
    if not sides:
        return ""
    w, h = b["size"]
    if _bar_share(_visible(w, h, ""), b["box"]) <= 0.01:
        return ""
    if all(k == "white" for _, k in sides.values()):
        return "packshot"
    cands = (["crop-x"] if {"L", "R"} & sides.keys() else []) + (["crop-y"] if {"T", "B"} & sides.keys() else [])
    return min(cands, key=lambda c: _bar_share(_visible(w, h, c), b["box"]))
