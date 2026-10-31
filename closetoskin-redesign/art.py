#!/usr/bin/env python3
"""Art-directed crops for version 4 (spec §5), ported from the photo editor's final_set.py.

Downloads the store's own photos from the Shopify CDN (the three ~1900px homepage assets A1, A7, A8 and eleven
800px product photos). For every slot it:
  1. asserts the crop box stays inside the 65px transparent corners (assets) or inside the content box in
     data/bars.json (product photos), so no rounded corner or baked bar survives;
  2. white-balances from a neutral patch, only where the table gives one (luma kept, target rgb(236,233,228));
  3. crops, then grades with the shared treatment in cts/imagery.py (saturation .88, output levels white #f0efeb,
     black rgb(30,27,24), gamma .97);
  4. writes src/img/{name}-{w}.webp at exactly the widths in cts.imagery.ART, never wider than the crop.
Corners come from CSS only. Faces are cropped out (neck-down) on every editorial and tile crop.

    python3 art.py                      # writes src/img/
    python3 art.py --proof sheet.jpg    # also a contact sheet to check by eye (write it outside the repo)
    python3 art.py --cache DIR          # keep the downloaded originals in DIR (default: a temp folder)
"""
import argparse
import json
import subprocess
import tempfile
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from cts.imagery import ART, PAPER, grade, white_balance

ROOT = Path(__file__).resolve().parent
OUT = ROOT / "src/img"
CDN = "https://cdn.shopify.com/s/files/1/0571/3733/2289/"
ASSETS = {"A1": "files/Image_new_1_Asset_1.png", "A7": "files/Image_new_1_Asset_7.png", "A8": "files/Image_new_1_Asset_8.png"}
QUALITY = 82

# slot: (source, crop box l,t,r,b in source pixels, neutral patch for white balance or None). Spec §5 table.
SET = {
    "hero-desktop": ("A8", (357, 20, 1850, 1886), None),          # 4:5
    "hero-phone": ("A8", (460, 250, 1850, 1640), None),           # 1:1, shown in a 5:4 frame
    "tile-camisoles": ("25.png", (40, 0, 640, 800), None),        # sara_ss; keep x < 690 (retouching edge)
    "tile-tank-tops": ("24.png", (40, 40, 640, 800), None),       # 707_02_sl; spec top 0 showed the chin
    "tile-short-sleeve": ("53.png", (130, 0, 730, 800), None),    # 707_03_mm
    "tile-long-sleeve": ("21.png", (60, 40, 660, 800), None),     # fiordaliso_ml; spec top 0 showed chin and lip
    "tile-bodysuits": ("65.png", (113, 35, 687, 800), (130, 400, 200, 600)),
    "tile-cardigans": ("27.png", (100, 0, 700, 800), (640, 60, 760, 160)),
    "tile-leggings": ("69.png", (113, 35, 687, 800), None),
    "story-knit": ("30.png", (60, 120, 660, 720), None),
    "story-lace-40": ("40.png", (150, 150, 620, 620), None),
    "story-weave": ("A1", (600, 1030, 1330, 1760), None),
    "bags-feature": ("A1", (220, 20, 1713, 1886), None),          # 4:5
    "jewel-lead": ("A7", (200, 30, 1680, 1880), None),            # 4:5
    "jewel-pearls": ("7.png", (80, 120, 680, 720), (420, 470, 560, 530)),
    "jewel-pendant": ("14.png", (125, 175, 625, 675), (600, 100, 760, 250)),
    "about-hands": ("A8", (300, 1100, 1877, 1886), None),         # 2:1
}


def fetch(key, cache):
    path = ASSETS.get(key, "products/" + key)
    dest = cache / path.replace("/", "_")
    if not dest.exists() or not dest.stat().st_size:
        subprocess.run(["curl", "-sSf", "--retry", "3", "-o", str(dest), CDN + path], check=True)
    return Image.open(dest)


def content_boxes():
    """{CDN file name: content box} for product photos (data/bars.json)."""
    return {row[3]: row[6] for row in json.loads((ROOT / "data/bars.json").read_text())}


def check_box(slot, key, src, box, boxes):
    l, t, r, b = box
    assert 0 <= l < r <= src.width and 0 <= t < b <= src.height, f"{slot}: box {box} outside {src.size}"
    if src.mode in ("RGBA", "LA") or "transparency" in src.info:
        alpha = src.convert("RGBA").getchannel("A")
        assert alpha.crop(box).getextrema()[0] == 255, f"{slot}: crop touches a transparent rounded corner"
    if key in boxes:
        cl, ct, cr, cb = boxes[key]
        assert cl <= l and ct <= t and r <= cr and b <= cb, f"{slot}: crop {box} reaches a baked bar (content {boxes[key]})"
    if key == "25.png":
        assert r < 690, "tile-camisoles: stay left of the retouching edge in 25.png"


def make(slot, src, box, patch):
    rgb = src.convert("RGB")
    if patch:
        rgb = white_balance(rgb, patch)
    g = grade(rgb.crop(box), PAPER)
    cw, ch, widths = ART[slot]
    assert g.size == (cw, ch), f"{slot}: crop is {g.size}, cts/imagery.py ART says {(cw, ch)}"
    out = []
    for w in widths:
        assert w <= cw, f"{slot}: {w}px would be wider than the crop ({cw}px)"
        h = round(ch * w / cw)
        im = g if w == cw else g.resize((w, h), Image.LANCZOS)
        dest = OUT / f"{slot}-{w}.webp"
        im.save(dest, quality=QUALITY, method=6)
        with Image.open(dest) as chk:
            assert chk.size == (w, h), f"{dest.name}: {chk.size}"
        out.append((dest, w, h))
    return g, out


def proof(cells, path):
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 13)
    except OSError:
        font = ImageFont.load_default()
    cols, cw, chh, th = 6, 310, 362, 300
    sheet = Image.new("RGB", (cols * cw, -(-len(cells) // cols) * chh), PAPER)
    d = ImageDraw.Draw(sheet)
    for i, (slot, key, box, im, files) in enumerate(cells):
        x, y = (i % cols) * cw, (i // cols) * chh
        t = im.copy()
        t.thumbnail((th, th))
        sheet.paste(t, (x, y))
        d.text((x, y + th + 3), f"{slot} [{key}]", fill=(113, 91, 67), font=font)
        d.text((x, y + th + 19), f"{box}", fill=(75, 75, 75), font=font)
        d.text((x, y + th + 35), "  ".join(f"{w}w {p.stat().st_size // 1024}KB" for p, w, h in files), fill=(75, 75, 75), font=font)
    sheet.save(path, quality=86)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--cache", type=Path, default=Path(tempfile.gettempdir()) / "cts-art-src")
    ap.add_argument("--proof", type=Path)
    a = ap.parse_args()
    assert set(SET) == set(ART), f"SET and ART differ: {set(SET) ^ set(ART)}"
    a.cache.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    boxes, sources, cells = content_boxes(), {}, []
    for slot, (key, box, patch) in SET.items():
        if key not in sources:
            sources[key] = fetch(key, a.cache)
        src = sources[key]
        check_box(slot, key, src, box, boxes)
        im, files = make(slot, src, box, patch)
        cells.append((slot, key, box, im, files))
        print(f"{slot:18} {key:7} {str(box):24} -> " + ", ".join(f"{w}x{h} {p.stat().st_size / 1024:.0f} KB" for p, w, h in files))
    if a.proof:
        proof(cells, a.proof)
        print("proof sheet ->", a.proof)


if __name__ == "__main__":
    main()
