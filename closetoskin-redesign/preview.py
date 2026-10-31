#!/usr/bin/env python3
"""Build a private review copy of the site for sharing as a claude.ai Artifact.

Differences from the production build (build.py):
- built with PREVIEW=1 and NOINDEX=1: every page carries a brown "preview" banner, sign-up forms are off and
  "Go to checkout" opens the demo checkout (DEMO_CHECKOUT follows PREVIEW); search engines are told to stay away
- links are relative, CSS and JS are inlined and the fonts are data URIs (by default in one shared assets/fonts.css,
  see PREVIEW_FONTS), because the viewer serves the site from a sub-path and allows no other host than Google Fonts
- catalogue photos are bundled in img/: each original is cropped to its content box from data/bars.json (no baked
  bars; the three STOCKMAN mannequins in spec §5 also lose their label), graded with the shared treatment in
  cts/imagery.py (packshots map white to #eae9e5) and saved as WebP, never wider than the source or IMG_WIDTH.
  Image URLs are also rewritten inside JSON (search-index.json and the &amp;-escaped data-item attributes); the front
  end passes them through CTS.url(). <meta> values (og:image) keep their absolute CDN URL.

    python3 preview.py                         # writes preview/ (index.html is the entry page)
    python3 preview.py preview-v4 v4           # a separately published copy, labelled "(v4)"
    python3 preview.py /tmp/somewhere/p v4     # any folder (absolute paths work too)

PREVIEW_CACHE=<dir> keeps the downloaded originals between runs (default: a folder in the system temp dir).
PREVIEW_FONTS chooses how the shipped Jost and Mulish files reach the pages (the viewer loads fonts only as data URIs
or from Google Fonts):
  file    (default) one shared stylesheet, assets/fonts.css, holds both fonts as data URIs and every page links it
          by relative path (the viewer serves an artifact's own files). The rest of the CSS and all JS stay inlined.
          The fonts are the shipped files, unchanged; this is what keeps the copy inside the spec §7 preview budget
          (25 MB in all, 260 KB a page): embedded in every page they would add about 65 KB x 153 pages.
  inline  the @font-face data URIs inside every page's <style> (about 65 KB more per page; over budget)
  google  Jost and Mulish from Google Fonts (the one external host the viewer allows)
"""
import base64
import html
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image, ImageChops, ImageStat

from cts.imagery import CARD, PAPER, bars_by_file, grade, is_packshot

ROOT = Path(__file__).resolve().parent
OUT = ROOT / (sys.argv[1] if len(sys.argv) > 1 else "preview")   # an absolute argument replaces ROOT
VERSION = sys.argv[2] if len(sys.argv) > 2 else ""
CACHE = Path(os.environ.get("PREVIEW_CACHE") or Path(tempfile.gettempdir()) / "cts-preview-src")
IMG_WIDTH = 800        # the catalogue sources are 800px (106 files) or 400px (69): never upscale
QUALITY = 82
PACK_FILL = 0.8        # a packshot's product fills at most 80% of its 4:5 frame
PACK_MIN_W = 640       # ... on a canvas at least this wide (or the source's width): the widest frame a catalogue photo
                       # fills is the 640px PDP slide (tablet), so a padded packshot is never shown above 1:1
CDN_BASE = "https://cdn.shopify.com/s/files/1/0571/3733/2289/"
CDN_RE = re.compile(r'https://cdn\.shopify\.com/s/files/1/0571/3733/2289/([^"?\s&]+)\?(?:v=[^&"\s]*&(?:amp;)?)?width=\d+')
BANNER = ('<div class="preview-bar" role="note">Closetoskin redesign preview{version} · not the live store · '
          'checkout is a demo: nothing is charged or sent</div>')
BANNER_CSS = (".preview-bar{background:#715b43;color:#f0efeb;font:600 .8125rem/1.5 var(--body);letter-spacing:.03em;"
              "text-align:center;padding-block:8px;padding-left:max(16px,env(safe-area-inset-left,0px));"
              "padding-right:max(16px,env(safe-area-inset-right,0px))}")
FONTS = os.environ.get("PREVIEW_FONTS") or "file"
assert FONTS in ("file", "inline", "google"), f"PREVIEW_FONTS must be file, inline or google, not {FONTS!r}"
GOOGLE_FONTS = FONTS == "google"
FONT_FACE_RE = re.compile(r"@font-face\{[^}]*url\(/assets/fonts/[^}]*\}")
FONTS_CSS = "assets/fonts.css"   # PREVIEW_FONTS=file: the shared font stylesheet, relative to OUT
# STOCKMAN mannequins (spec §5): crop below the dress-form label, in source pixels; inside their bars.json content box
STOCKMAN = {"9.png": (113, 83, 687, 800), "5.png": (113, 160, 687, 800), "6.png": (113, 125, 687, 800)}
GOOGLE_CSS = "https://fonts.googleapis.com/css2?family=Jost:wght@100..900&family=Mulish:wght@200..1000&display=swap"
MIME = {".woff2": "font/woff2", ".svg": "image/svg+xml", ".png": "image/png", ".webp": "image/webp", ".jpg": "image/jpeg"}


def flat(path):
    return re.sub(r"[^A-Za-z0-9._-]", "_", path) + ".webp"


def local_link(path, prefix):
    """Root-relative path (without its leading /) -> relative link to the static file, keeping ?query and #hash."""
    m = re.match(r"([^?#]*)(.*)", path, re.S)
    p, rest = m.group(1), m.group(2)
    if p == "" or p.endswith("/"):
        p += "index.html"
    return prefix + p + rest


def rel(url, prefix):
    """Rewrite one URL for the preview: root-relative -> relative; everything else unchanged."""
    if url.startswith("/") and not url.startswith("//"):
        return local_link(url[1:], prefix)
    return url


def srcset(value, prefix):
    """Rewrite each candidate; when every candidate is the same bundled file, keep just that file."""
    cands = [c.strip().split() for c in value.split(",") if c.strip()]
    cands = [[rel(c[0], prefix)] + c[1:] for c in cands]
    if len({c[0] for c in cands}) == 1:
        return cands[0][0]
    return ", ".join(" ".join(c) for c in cands)


def inline_urls(css):
    """Fonts (and any other root-relative url() in the CSS) become data URIs: the viewer loads nothing else.
    The shipped @font-face rules leave the page CSS unless PREVIEW_FONTS=inline: with "file" they live in the shared
    assets/fonts.css (font_css()), with "google" Google Fonts serves the same families."""
    if FONTS != "inline":
        css = FONT_FACE_RE.sub("", css)
    def sub(m):
        f = OUT / m.group(1)
        if not f.is_file():
            raise SystemExit(f"preview: CSS refers to a missing file /{m.group(1)}")
        return f"url(data:{MIME.get(f.suffix, 'application/octet-stream')};base64,{base64.b64encode(f.read_bytes()).decode()})"
    css = re.sub(r'url\(["\']?/(?!/)([^)"\']+)["\']?\)', sub, css)
    assert "url(/" not in css, "a CSS url() was not embedded"
    return css


def font_css(css):
    """PREVIEW_FONTS=file: the shipped @font-face rules with their fonts as data URIs, for assets/fonts.css."""
    faces = FONT_FACE_RE.findall(css)
    assert len(faces) == 2, f"expected the Jost and Mulish @font-face rules, found {len(faces)}"
    out = "".join(faces)
    out = re.sub(r'url\(["\']?/(?!/)([^)"\']+)["\']?\)', lambda m: (
        f"url(data:{MIME.get(Path(m.group(1)).suffix, 'application/octet-stream')};base64,"
        f"{base64.b64encode((OUT / m.group(1)).read_bytes()).decode()})"), out)
    assert "url(/" not in out, "a font url() was not embedded"
    return out


def ascii_js(js):
    """Non-ASCII characters as \\uXXXX escapes (valid in strings, templates, regexes and identifiers), so the inlined
    script reads the same whatever charset the viewer serves the page with."""
    def esc(m):
        b = m.group().encode("utf-16-be")
        return "".join(f"\\u{b[i]:02x}{b[i + 1]:02x}" for i in range(0, len(b), 2))
    return re.sub(r"[^\x00-\x7f]", esc, js)


def ascii_css(css):
    return re.sub(r"[^\x00-\x7f]", lambda m: f"\\{ord(m.group()):x} ", css)


def ascii_html(s):
    """The entry page loses its <meta charset> to the viewer's skeleton: write every non-ASCII character as a
    character reference (scripts get JS escapes; text/x-tpl templates, which end up in innerHTML, references)."""
    ent = lambda t: re.sub(r"[^\x00-\x7f]", lambda m: f"&#x{ord(m.group()):x};", t)
    out = []
    for part in re.split(r"(<script\b[^>]*>.*?</script>)", s, flags=re.S):
        m = re.match(r"(<script\b[^>]*>)(.*?)(</script>)$", part, re.S)
        if m:
            js = not re.search(r'\stype="(?!text/javascript"|module")', m.group(1))
            part = m.group(1) + (ascii_js(m.group(2)) if js else ent(m.group(2))) + m.group(3)
        else:
            part = ent(part)
        out.append(part)
    return "".join(out)


# --------------------------------------------------------------------------- catalogue pass (spec §5)


def packshot_box(box, size):
    """A 4:5 box centred on the product with breathing room (the card and PDP frames are 4:5 and cover), at least
    PACK_MIN_W (or the source width) wide, so padding never leaves the frame showing the product above its own pixels."""
    l, t, r, b = box
    w = max((r - l) / PACK_FILL, (b - t) / (PACK_FILL * 1.25), min(size[0], PACK_MIN_W))
    h = w * 1.25
    cx, cy = (l + r) / 2, (t + b) / 2
    return round(cx - w / 2), round(cy - h / 2), round(cx + w / 2), round(cy + h / 2)


def edge_white(im, box):
    """Along the inside edge of the content box: the share of near-white pixels (high for a product on white, low for
    a photo that fills its box, as some 400px shots in a white frame do) and their mean colour, used to pad."""
    l, t, r, b = box
    total, n, acc = 0, 0, [0.0, 0.0, 0.0]
    for strip in ((l, t, r, t + 3), (l, b - 3, r, b), (l, t, l + 3, b), (r - 3, t, r, b)):
        c = im.crop(strip)
        ch = c.split()
        mask = ImageChops.darker(ImageChops.darker(ch[0], ch[1]), ch[2]).point([255 * (v >= 240) for v in range(256)])
        st = ImageStat.Stat(c, mask)
        total += c.width * c.height
        if st.count[0]:
            n += st.count[0]
            acc = [a + m * st.count[0] for a, m in zip(acc, st.mean)]
    colour = tuple(round(a / n) for a in acc) if n else (255, 255, 255)
    return n / max(total, 1), colour


FEATHER = 24           # px: a packshot photo's plain edges fade into the canvas over this width (no visible seam)


def feather(part, sides):
    """Alpha mask for pasting a packshot photo onto its canvas: a linear ramp over FEATHER px on each side that sits
    inside the canvas and is plain background (>=95% near-white), so the product itself never fades."""
    import numpy as np
    a = np.asarray(part.convert("RGB"), dtype=np.int16)
    h, w = a.shape[:2]
    f = min(FEATHER, w // 4, h // 4)
    mask = np.ones((h, w), dtype=np.float32)
    near = a.min(axis=2) >= 235
    ramp = (np.arange(f, dtype=np.float32) + 0.5) / f
    strips = {"L": (np.s_[:, :f], ramp[None, :]), "R": (np.s_[:, w - f:], ramp[::-1][None, :]),
              "T": (np.s_[:f, :], ramp[:, None]), "B": (np.s_[h - f:, :], ramp[::-1][:, None])}
    for side, (sl, r) in strips.items():
        if f and sides.get(side) and near[sl].mean() >= 0.95:
            mask[sl] = np.minimum(mask[sl], r)
    return Image.fromarray((mask * 255).round().astype(np.uint8), "L")


def treat(im, entry):
    """Crop away the baked bars, grade, cap the width (spec §5 catalogue pass).
    A product on white (a packshot, or white bars around a product) is set on a 4:5 canvas of its own white, with room,
    so the 4:5 cover frames never clip it, and graded so white becomes #eae9e5 (--card). Everything else is cropped
    to its content box and graded onto #f0efeb; packshots by the spec rule keep the #eae9e5 white either way."""
    if im.mode != "RGB":
        im = im.convert("RGBA")
        im = Image.alpha_composite(Image.new("RGBA", im.size, (255, 255, 255, 255)), im).convert("RGB")
    paper = PAPER
    if entry:
        k = im.width / entry["size"][0]
        box = [round(v * k) for v in entry["box"]]
        if entry["file"] in STOCKMAN:   # below the dress-form label (spec §5), still inside the content box
            cut = [round(v * k) for v in STOCKMAN[entry["file"]]]
            assert box[0] <= cut[0] and box[1] <= cut[1] and cut[2] <= box[2] and cut[3] <= box[3], entry["file"]
            box = cut
        white = bool(entry["bars"]) and all(" white " in x for x in entry["bars"])
        pack = is_packshot(entry)
        share, fill = edge_white(im, box)
        if (pack or white) and share >= 0.5:
            paper = CARD
            l, t, r, b = packshot_box(box, im.size)
            # only the photo inside its content box goes onto a canvas of the photo's own white (the baked pure-white
            # bars around it would show as a lighter frame once graded), and its plain edges fade into that white
            canvas = Image.new("RGB", (r - l, b - t), fill)
            cl, ct, cr, cb = max(l, box[0]), max(t, box[1]), min(r, box[2]), min(b, box[3])
            part = im.crop((cl, ct, cr, cb))
            canvas.paste(part, (cl - l, ct - t), feather(part, {"L": cl > l, "T": ct > t, "R": cr < r, "B": cb < b}))
            im = canvas
        else:
            paper = CARD if pack else PAPER
            if box != [0, 0, im.width, im.height]:
                im = im.crop(box)
    im = grade(im, paper)
    if im.width > IMG_WIDTH:
        im = im.resize((IMG_WIDTH, round(im.height * IMG_WIDTH / im.width)), Image.LANCZOS)
    return im


def fetch(path, boxes):
    """Download the original once (cached), treat it, save img/<flat>.webp. Returns (path, size, packshot)."""
    CACHE.mkdir(parents=True, exist_ok=True)
    src = CACHE / re.sub(r"[^A-Za-z0-9._-]", "_", path)
    if not src.exists() or not src.stat().st_size:
        tmp = src.with_suffix(src.suffix + ".part")
        subprocess.run(["curl", "-sSf", "--retry", "3", "-o", str(tmp), CDN_BASE + path], check=True)
        tmp.replace(src)
    entry = boxes.get(path.rsplit("/", 1)[-1])
    with Image.open(src) as im:
        out = treat(im, entry)
    out.save(OUT / "img" / flat(path), quality=QUALITY, method=6)
    return path, out.size, bool(entry and is_packshot(entry))


# --------------------------------------------------------------------------- pages


def lean_bundles():
    """CSS and JS without the demo-checkout files. Those act only on /checkout/ (#co, .co-*), which keeps the full
    bundles; leaving them off every other page keeps each page lighter (spec §7 preview budget)."""
    code = ("import json,sys;from cts import assets;"
            "sys.stdout.write('\\n'+json.dumps([assets.bundle_css(),assets.bundle_js()]))")
    env = {**os.environ, "PREVIEW": "0", "DEMO_CHECKOUT": "0", "DIST": str(OUT)}
    r = subprocess.run([sys.executable, "-c", code], env=env, cwd=ROOT, capture_output=True, text=True, check=True)
    css, js = json.loads(r.stdout.rstrip().rsplit("\n", 1)[-1])
    return css, js


def rewrite_page(page, css, js, banner):
    depth = len(page.relative_to(OUT).parts) - 1
    prefix = "../" * depth
    s = page.read_text(encoding="utf-8")
    # <meta> values (og:image) are never fetched by the page: they keep their absolute CDN URL
    metas = []
    s = re.sub(r"<meta\b[^>]*>", lambda m: metas.append(m.group(0)) or f"<!--CTS-META-{len(metas) - 1}-->", s)
    found = {m.group(1) for m in CDN_RE.finditer(s)}
    # catalogue images -> bundled files, also inside JSON in attributes (where & is &amp;); in attributes "/img/…" is
    # made relative below, in JSON the front end passes it through CTS.url()
    s = CDN_RE.sub(lambda m: "/img/" + flat(m.group(1)), s)
    s = re.sub(r"<!--CTS-META-(\d+)-->", lambda m: metas[int(m.group(1))], s)
    # structured data serves search engines only, and this copy is noindex
    s = re.sub(r'<script type="application/ld\+json">.*?</script>\n?', "", s, flags=re.S)
    s = re.sub(r'<link rel="preconnect"[^>]*>\n?', "", s)
    s = re.sub(r'<link rel="preload" href="/assets/fonts/[^"]*"[^>]*>\n?', "", s)
    s = re.sub(r'<link rel="stylesheet" href="/assets/styles\.css[^"]*">', "<!--CTS-CSS-->", s)
    if GOOGLE_FONTS:
        s = s.replace("<!--CTS-CSS-->", '<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>'
                      f'<link rel="stylesheet" href="{html.escape(GOOGLE_CSS)}">\n<!--CTS-CSS-->', 1)
    elif FONTS == "file":   # made relative with the other links below
        s = s.replace("<!--CTS-CSS-->", f'<link rel="stylesheet" href="/{FONTS_CSS}">\n<!--CTS-CSS-->', 1)
    s = re.sub(r'<script src="/assets/app\.js[^"]*" defer></script>\n?', "", s)

    # forms: never post to the live shop; site-internal actions become relative
    def form(m):
        tag = m.group(0)
        act = re.search(r'\saction="([^"]*)"', tag)
        if act and act.group(1).startswith("/") and not act.group(1).startswith("//"):
            return tag.replace(act.group(0), f' action="{rel(act.group(1), prefix)}"')
        return re.sub(r'\s(?:method|action)="[^"]*"', "", tag)
    s = re.sub(r"<form\b[^>]*>", form, s)

    # one bundled file per catalogue image: an <img> whose srcset only names its src needs neither srcset nor sizes
    def img(m):
        tag = m.group(0)
        src, ss = re.search(r'\ssrc="([^"]*)"', tag), re.search(r'\ssrcset="([^"]*)"', tag)
        if src and ss and src.group(1).startswith("/img/") and \
                {c.strip().split()[0] for c in ss.group(1).split(",") if c.strip()} == {src.group(1)}:
            tag = re.sub(r'\s(?:srcset|sizes)="[^"]*"', "", tag)
        return tag
    s = re.sub(r"<img\b[^>]*>", img, s)
    # attributes only (whitespace before the name, so data-src and JSON are left to CTS.url())
    s = re.sub(r'(\s)(srcset|imagesrcset)="([^"]*)"',
               lambda m: f'{m.group(1)}{m.group(2)}="{html.escape(srcset(html.unescape(m.group(3)), prefix))}"', s)
    s = re.sub(r'(\s)(href|src|poster)="(/(?!/)[^"]*)"', lambda m: f'{m.group(1)}{m.group(2)}="{rel(m.group(3), prefix)}"', s)
    s = re.sub(r"(<body[^>]*>)\n?", lambda m: m.group(1) + "\n" + banner + "\n", s, count=1)
    if depth == 0 and page.name == "index.html":
        # The viewer may wrap the entry page in its own document skeleton, so <head> and <body> go. The doctype, <html
        # lang> and <meta charset> stay on top: inside a wrapper they are ignored (the lang merges onto the root), and
        # served as it is the page must still sniff as HTML (the viewer refuses other content), render in standards
        # mode (quirks mode stretched the home finder by ~700px) and declare its language (axe html-has-lang).
        # The viewport meta stays too: the phone layout depends on it.
        s = re.sub(r"<title>.*?</title>", f"<title>Closetoskin Redesign {VERSION or 'Preview'}</title>", s, count=1)
        body = re.search(r'<body(?:\s+class="([^"]*)")?>\n', s)
        if body:
            # the body class comes back through a script placed after the banner, when document.body exists
            keep = (f'<script>document.body.classList.add({", ".join(json.dumps(c) for c in body.group(1).split())})'
                    f"</script>\n") if body.group(1) else ""
            s = s.replace(body.group(0) + banner + "\n", banner + "\n" + keep, 1)
        for tag in ("<head>\n", "</head>\n", "</body>\n", "</html>"):
            s = s.replace(tag, "", 1)
        assert s.startswith('<!doctype html>\n<html lang="en">\n<meta charset="utf-8">\n'), "entry page skeleton changed"
        s = ascii_html(s)
        end = len(s.rstrip())
    else:
        end = s.rindex("</body>")
    # CSS and JS go in last, so no rewrite above ever touches their text
    script = f'<script>window.CTS_ROOT="{prefix}";window.CTS_PREVIEW=1;</script><script>{js}</script>\n'
    s = s[:end] + "\n" + script + s[end:]
    s = s.replace("<!--CTS-CSS-->", f"<style>{css}</style>", 1)
    page.write_text(s, encoding="utf-8")
    return found


def check_links(pages):
    """Every relative href/src/srcset in the pages, and every root path in JSON, must resolve to a bundled file.
    Template placeholders ({u}, {i}) in <template> and text/x-tpl blocks are skipped."""
    missing = set()
    for page in pages:
        s = re.sub(r"<style>.*?</style>|<script>.*?</script>", "", page.read_text(encoding="utf-8"), flags=re.S)   # inlined CSS/JS
        urls = re.findall(r'\s(?:href|src|action)="([^"]*)"', s)
        for v in re.findall(r'\s(?:srcset|imagesrcset)="([^"]*)"', s):
            urls += [c.strip().split()[0] for c in v.split(",") if c.strip()]
        for u in urls:
            u = html.unescape(u)
            if not u or "{" in u or re.match(r"^(?:[a-z]+:|#|//)", u):
                continue
            p = (page.parent / re.split(r"[?#]", u)[0]).resolve()
            if p.is_dir():
                p = p / "index.html"
            if not p.is_file():
                missing.add((page.relative_to(OUT).as_posix(), u))
        for u in re.findall(r'(?:&quot;|")(/(?:img|assets|products|collections|pages|search|checkout)/[^&"]*)(?:&quot;|")', s):
            if not (OUT / re.split(r"[?#]", local_link(u[1:], ""))[0]).is_file():
                missing.add((page.relative_to(OUT).as_posix(), u))
    return sorted(missing)


def main():
    if OUT.exists():
        shutil.rmtree(OUT)
    OUT.parent.mkdir(parents=True, exist_ok=True)   # build.py creates only the last folder
    env = {**os.environ, "NOINDEX": "1", "PREVIEW": "1", "DIST": str(OUT)}
    subprocess.run([sys.executable, str(ROOT / "build.py")], env=env, check=True, cwd=ROOT)

    styles = (OUT / "assets/styles.css").read_text(encoding="utf-8")
    if FONTS == "file":
        (OUT / FONTS_CSS).write_text(ascii_css(font_css(styles)), encoding="utf-8")
    full = (ascii_css(inline_urls(styles) + BANNER_CSS), ascii_js((OUT / "assets/app.js").read_text(encoding="utf-8")))
    css, js = lean_bundles()
    lean = (ascii_css(inline_urls(css) + BANNER_CSS), ascii_js(js))
    for c, j in (full, lean):
        assert "</style" not in c.lower() and "</script" not in j.lower(), "CSS or JS would end its inline tag early"
    banner = BANNER.format(version=f" ({VERSION})" if VERSION else "")

    images = set()
    pages = sorted(OUT.rglob("*.html"))
    for page in pages:
        images |= rewrite_page(page, *(full if page.relative_to(OUT).parts[0] == "checkout" else lean), banner)

    index = OUT / "search-index.json"
    s = index.read_text(encoding="utf-8")
    images.update(m.group(1) for m in CDN_RE.finditer(s))
    index.write_text(CDN_RE.sub(lambda m: "/img/" + flat(m.group(1)), s), encoding="utf-8")
    json.loads(index.read_text(encoding="utf-8"))

    (OUT / "img").mkdir()
    boxes = bars_by_file()
    with ThreadPoolExecutor(8) as pool:
        done = list(pool.map(lambda p: fetch(p, boxes), sorted(images)))
    unknown = [p for p, _, _ in done if p.rsplit("/", 1)[-1] not in boxes]
    if unknown:
        print(f"WARNING: {len(unknown)} images have no content box in data/bars.json (graded, not cropped): {unknown[:5]}")

    # CSS and JS are inlined, the fonts are data URIs (in assets/fonts.css, inlined, or from Google Fonts); the
    # art-directed images, favicon and apple-touch icon stay as files
    for leftover in ("assets/styles.css", "assets/app.js", "assets/fonts", "_redirects", "_headers", "robots.txt", "sitemap.xml"):
        p = OUT / leftover
        shutil.rmtree(p) if p.is_dir() else p.unlink(missing_ok=True)
    for keep in ("favicon.svg", "apple-touch-icon.png", "search-index.json", "index.html") + ((FONTS_CSS,) if FONTS == "file" else ()):
        assert (OUT / keep).is_file(), f"preview: {keep} is missing"

    missing = check_links(pages)
    for page, u in missing[:20]:
        print(f"WARNING: broken link in {page}: {u}")
    files = [p for p in OUT.rglob("*") if p.is_file()]
    size = sum(p.stat().st_size for p in files)
    biggest = max(pages, key=lambda p: p.stat().st_size)
    over = sum(p.stat().st_size > 260 * 1024 for p in pages)
    print(f"preview: {len(pages)} pages, {len(images)} catalogue images, {len(files)} files, {size / 1e6:.1f} MB "
          f"(fonts: {FONTS}) -> {OUT}")
    print(f"largest page before images: {biggest.relative_to(OUT)} {biggest.stat().st_size / 1024:.0f} KB "
          f"({over} pages over 260 KB); broken links: {len(missing)}")


if __name__ == "__main__":
    main()
