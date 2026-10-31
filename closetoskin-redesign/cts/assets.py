"""Static assets: CSS/JS bundles, fonts, images, favicon, redirects, headers, robots, sitemap, search index."""
import hashlib
import json
import os
import re
import shutil
import subprocess

from PIL import Image

from . import config as C
from . import shell
from .shell import BUTTERFLY_PATH, BUTTERFLY_VIEWBOX

CSS_DIR = C.ROOT / "src/css"
JS_DIR = C.ROOT / "src/js"


# Optional minifier: esbuild-wasm (npm). Set ESBUILD_WASM to its folder; without it a simple minifier is used.
ESBUILD = os.environ.get("ESBUILD_WASM", "/tmp/claude-0/-home-user-ClaudeToken/7806656f-c485-5c9c-bd22-ea313e4247ff/scratchpad/tools/node_modules/esbuild-wasm")


def _files(d, ext):
    """Bundle parts in name order; files with "demo" in the name ship only in the review copy (DEMO_CHECKOUT)."""
    return [f for f in sorted(d.glob(f"*.{ext}")) if C.DEMO_CHECKOUT or "demo" not in f.name]


def _esbuild(code, loader):
    if not os.path.isdir(ESBUILD):
        return None
    js = ("const e=require(process.argv[1]);let s='';process.stdin.on('data',d=>s+=d).on('end',()=>{"
          "process.stdout.write(e.transformSync(s,{loader:process.argv[2],minify:true,target:'es2019',logLevel:'silent'}).code)})")
    r = subprocess.run(["node", "-e", js, ESBUILD, loader], input=code, capture_output=True, text=True)
    return r.stdout if r.returncode == 0 and r.stdout else None


def bundle_css():
    css = "\n".join(f.read_text() for f in _files(CSS_DIR, "css"))
    css = re.sub(r"/\*.*?\*/", "", css, flags=re.S)
    css = re.sub(r"\s*\n\s*", "", css)
    css = re.sub(r"\s*([{};,>])\s*", r"\1", css)
    return css.replace(";}", "}")


_JS_CACHE = {}


def bundle_js():
    """Each file runs in its own scope; modules share state only through window.CTS (src/js/00-core.js).
    A file that fails `node --check` is left out with a warning (STRICT_JS=1 makes that an error)."""
    if "js" in _JS_CACHE:
        return _JS_CACHE["js"]
    parts = []
    for f in _files(JS_DIR, "js"):
        chk = subprocess.run(["node", "--check", str(f)], capture_output=True, text=True)
        if chk.returncode:
            msg = f"JS syntax error in {f.name}: {chk.stderr.strip().splitlines()[-1] if chk.stderr.strip() else ''}"
            if os.environ.get("STRICT_JS") == "1":
                raise SystemExit(msg)
            print("WARNING: skipped", msg)
            continue
        parts.append(f"(()=>{{try{{\n{f.read_text()}\n}}catch(e){{console.error('{f.name}',e)}}}})();")
    code = "\n".join(parts)
    _JS_CACHE["js"] = _esbuild(code, "js") or "\n".join(
        l for l in (x.rstrip() for x in code.splitlines()) if l.strip() and not l.strip().startswith("//"))
    return _JS_CACHE["js"]


def versions():
    h = lambda b: hashlib.md5(b.encode()).hexdigest()[:8]
    shell.ASSET_V.update({"css": h(bundle_css()), "js": h(bundle_js())})


def build_assets(products, best):
    from . import search
    ad = C.DIST / "assets"
    (ad / "fonts").mkdir(parents=True, exist_ok=True)
    for f in (C.ROOT / "src/fonts").glob("*.woff2"):
        shutil.copy(f, ad / "fonts" / f.name)
    shutil.copytree(C.ROOT / "src/img", ad / "img")
    (ad / "styles.css").write_text(bundle_css())
    (ad / "app.js").write_text(bundle_js())
    (C.DIST / "favicon.svg").write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><rect width="64" height="64" fill="#f0efeb"/>'
        f'<svg x="7" y="9" width="50" height="46" viewBox="{BUTTERFLY_VIEWBOX}"><path fill="#6c6b71" d="{BUTTERFLY_PATH}"/></svg></svg>')
    src = Image.open(C.ROOT / "src/brand/butterfly-src.png").convert("RGBA")
    alpha = src.convert("L").point(lambda v: 255 - v)   # dark butterfly on light ground -> mask
    if src.getextrema()[3][0] < 255:                   # source already has transparency
        alpha = src.getchannel("A")
    icon = Image.new("RGB", (180, 180), (240, 239, 235))
    mark = Image.new("RGB", src.size, (108, 107, 113))
    scale = 130 / max(src.size)
    size = (round(src.width * scale), round(src.height * scale))
    icon.paste(mark.resize(size), ((180 - size[0]) // 2, (180 - size[1]) // 2), alpha.resize(size))
    icon.save(C.DIST / "apple-touch-icon.png")
    (C.DIST / "search-index.json").write_text(json.dumps(search.index(products, best), ensure_ascii=False, separators=(",", ":")))
    (C.DIST / "_redirects").write_text("\n".join([
        "/pages/photo-gallery /collections/all/ 301",
        "/pages/returns-exchanges /pages/shipping-returns/ 301",
        "/collections/frontpage /collections/bestsellers/ 301",
        "/collections/frontpage/ /collections/bestsellers/ 301",
        "/collections/:c/products/:h /products/:h/ 301",
        "/policies/refund-policy /pages/shipping-returns/ 301",
        "/policies/shipping-policy /pages/shipping-returns/ 301",
        "/policies/* /pages/terms-conditions/ 301",
    ]) + "\n")
    (C.DIST / "_headers").write_text("/assets/*\n  Cache-Control: public, max-age=31536000, immutable\n"
                                     "/*\n  X-Content-Type-Options: nosniff\n  Referrer-Policy: strict-origin-when-cross-origin\n"
                                     "  Permissions-Policy: camera=(), microphone=(), geolocation=()\n" + ("  X-Robots-Tag: noindex\n" if C.NOINDEX else ""))
    robots = "User-agent: *\nDisallow: /\n" if C.NOINDEX else f"User-agent: *\nAllow: /\nDisallow: /search/\nDisallow: /checkout/\n\nSitemap: {C.SITE_URL}/sitemap.xml\n"
    (C.DIST / "robots.txt").write_text(robots)


def write_sitemap():
    day = C.TODAY.isoformat()
    urls = "".join(f"<url><loc>{C.SITE_URL}{u}</loc><lastmod>{day}</lastmod></url>" for u in shell.SITEMAP)
    (C.DIST / "sitemap.xml").write_text(f'<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">{urls}</urlset>\n')
