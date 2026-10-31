"""Art-directed images (made by art.py into src/img/) and catalogue image helpers.

ART: name -> (crop width, crop height, export widths). Files are src/img/{name}-{w}.webp.
Boxes and widths follow spec §5; art.py must write exactly these names and widths.
"""
import html
import json

from .config import ROOT

e = lambda s: html.escape(str(s), quote=True)

ART = {
    "hero-desktop": (1493, 1866, (640, 1000)),
    "hero-phone": (1390, 1390, (480, 800)),
    "tile-camisoles": (600, 800, (600,)),
    "tile-tank-tops": (600, 800, (600,)),
    "tile-short-sleeve": (600, 800, (600,)),
    "tile-long-sleeve": (600, 800, (600,)),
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


_BARS = None


def bars():
    """{(handle, image index): {"file", "size": [w,h], "bars": [...], "box": [l,t,r,b]}} from data/bars.json."""
    global _BARS
    if _BARS is None:
        _BARS = {}
        for cat, handle, idx, file, size, bar, box in json.loads((ROOT / "data/bars.json").read_text()):
            _BARS[(handle, idx)] = {"cat": cat, "file": file, "size": size, "bars": bar, "box": box}
    return _BARS


def frame_cls(p, idx=0):
    """Production fallback class for a card/PDP frame (spec §5): crop-x, crop-y, packshot or ''.
    Owned by the imagery work package; until then returns ''."""
    return ""
