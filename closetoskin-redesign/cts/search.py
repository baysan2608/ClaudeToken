"""Search overlay, /search/ page and search-index.json (§2.6, F9). Owner: WP4 search + size.

Index rows (CONTRACTS.md): products {n u i p m b h l g w wool cat t v k} plus three display extras for the /search/ grid:
`iw` (source width of image #0, so srcsets never ask for more), `c` (swatch hexes when a piece has 2+ colours) and `fc`
(frame class from imagery, only when set). Collections and pages are {type:"c", n, u, k, count} (fibre pages also carry `w`)
and sit after the products.

`k` is one lowercase, accent-folded string of tokens. Its FIRST token is the compact code (lowercase; spaces, _ - / .
removed: "90904ml", "emilyss", "1r058c"); 30-search.js reads it from there for the exact-code rank.
Matching (30-search.js): every query word is the start of a token in k, or the compact query equals or prefixes the code.
"""
import re
import unicodedata

from . import shell
from .config import HOURS
from .data import (UNDERWEAR_STYLES, STYLE_SHORT, JEWELLERY_TYPES, FIBRES, FIBRE_ORDER, COLOURS, lines, line_slug,
                   card_meta)
from .imagery import frame_cls
from .shell import ICONS, e, img_url

PLACEHOLDER = "search wool, silk, camisole, ull, silke…"
GUIDE = "/pages/wool-silk-guide/"
SIZE_URL = GUIDE + "#size"
TOP_GROUPS = {"tank-tops", "short-sleeve-tops", "long-sleeve-tops"}
# jewellery type -> words (English singular/plural + the Norwegian from §2.6)
JEWEL_WORDS = {"necklaces": "necklace necklaces halskjede", "bracelets": "bracelet bracelets armbånd",
               "earrings": "earring earrings øredobber", "rings": "ring rings"}
BAG_WORDS = "handbag handbags bag bags veske vesker woven leather made in italy"
JEWEL_ALL = "jewellery jewelry smykker accessories maria calderara"


# --------------------------------------------------------------------------- keywords

def fold(s):
    """Lowercase and strip accents (å->a, é->e), as 30-search.js folds a query. ø and æ stay; tokens() adds o/ae twins."""
    return "".join(c for c in unicodedata.normalize("NFD", str(s).lower()) if not unicodedata.combining(c))


def compact(code):
    return re.sub(r"[\s_\-/.]+", "", fold(code))


def tokens(*parts):
    """Unique tokens; one with ø or æ also gets its plain twin ("trøye" + "troye"), so both spellings match."""
    out = []
    for part in parts:
        for t in re.split(r"[^a-z0-9%øæ]+", fold(part or "")):
            for x in (t, t.replace("ø", "o").replace("æ", "ae")):
                if x and x not in out:
                    out.append(x)
    return out


def keywords(first, *parts):
    """k: the compact code first (or a sentinel for collections/pages), then unique tokens."""
    rest = [t for t in tokens(*parts) if t != first]
    return " ".join([first] + rest)


def product_words(p):
    w = [p["display"], p["name"], p["code"], p["cat"]]
    cat, f, g, style = p["cat"], p["fibre"], p["group"], p["style"] or ""
    if cat == "underwear":
        F = FIBRES[f]
        w += [p["comp"], F["label"], F["name"], f, style, UNDERWEAR_STYLES[g][0], STYLE_SHORT[g], g, "underwear", p["line"]]
        if p["wool"]:
            w += ["ull", "wool"]
        if "silk" in p["comp"]:
            w += ["silke", "silk"]
        if f == "silk":
            w += ["ren", "pure"]
        if f in ("8515", "7030"):
            w += ["varm", "warm", "thermal"]
        if style == "Camisole":
            w.append("singlet")
        if g in TOP_GROUPS:
            w += ["trøye", "topp", "top", "tops"]
        if style.startswith("Long-Sleeve"):
            w += ["langermet", "long sleeve"]
        if "Turtleneck" in style:
            w.append("høyhalset")
        if g == "bodysuits":
            w += ["body", "bodysuit"]
        if style == "Culotte Briefs":
            w += ["truse", "truser", "briefs"]
    elif cat == "handbags":
        w.append(BAG_WORDS)
    else:
        w += [JEWEL_ALL, JEWEL_WORDS[g]]
    w += p["colours"]
    return w


# --------------------------------------------------------------------------- index

def _product_row(p):
    im = p["images"][0] if p["images"] else None
    price = p["price"]
    row = {"n": p["display"], "u": p["url"], "i": img_url(im, 120) if im else "", "p": int(price) if float(price).is_integer() else price,
           "m": p["code"] if p["cat"] == "accessories" else card_meta(p), "b": bool(p.get("best")), "h": p["handle"],
           "l": p["line"], "g": p["group"], "w": p["fibre"], "wool": p["wool"], "cat": p["cat"], "t": p["tier"]}
    if p["variants"]:   # all products, so the cart can offer one-tap picks for bags and jewellery too
        row["v"] = [[v["id"], v["colour"], v["size"], int(v["price"]) if float(v["price"]).is_integer() else v["price"]]
                    for v in p["variants"]]
    row["k"] = keywords(compact(p["code"]), *product_words(p))
    if im:
        row["iw"] = im["w"]
    if len(p["colours"]) > 1:
        row["c"] = [COLOURS.get(c, "#bbb") for c in p["colours"]]
    fc = frame_cls(p, 0)
    if fc:
        row["fc"] = fc
    return row


def categories(products):
    """Pseudo-entries (type "c") for the 7 styles, 4 fibres, 15 lines, handbags, jewellery and its types, gifts and the
    help pages. Their k starts with "~" so it never equals a compact code."""
    under = [p for p in products if p["cat"] == "underwear"]
    out = []

    def add(n, u, words, count=0, **extra):
        out.append({"type": "c", "n": n, "u": u, "k": keywords("~", n, words), "count": count, **extra})

    for s, (single, title, h1, _) in UNDERWEAR_STYLES.items():
        extra = []
        if s == "camisoles":
            extra.append("camisole singlet")
        if s in TOP_GROUPS:
            extra.append("top tops trøye topp")
        if s == "long-sleeve-tops":
            extra.append("langermet turtleneck turtlenecks høyhalset mock neck")
        if s == "bodysuits":
            extra.append("body bodysuit")
        if s == "leggings-briefs":
            extra.append("legging shorts culotte truse truser")
        if s == "cardigans-boleros":
            extra.append("cardigan bolero gilet gilets")
        add(h1, f"/collections/{s}/", " ".join([single, title, STYLE_SHORT[s], "underwear"] + extra),
            sum(p["group"] == s for p in under))
    for k in FIBRE_ORDER:
        F = FIBRES[k]
        words = [F["label"], F["name"], k, "underwear", "fibre"]
        if k != "silk":
            words.append("ull wool")
        if k in ("8515", "7030"):
            words.append("varm warm thermal")
        if k == "silk":
            words.append("silke ren pure")
        add(F["label"], f"/collections/{F['slug']}/", " ".join(words), sum(p["fibre"] == k for p in under), w=k)
    for line, pieces in lines(products).items():
        add(f"the {line} line", f"/collections/{line_slug(line)}/", f"{line} line", len(pieces))
    add("handbags", "/collections/handbags/", BAG_WORDS, sum(p["cat"] == "handbags" for p in products))
    jew = [p for p in products if p["cat"] == "accessories"]
    add("jewellery", "/collections/accessories/", JEWEL_ALL, len(jew))
    for s, v in JEWELLERY_TYPES.items():
        add(v[2], f"/collections/{s}/", JEWEL_WORDS[s] + " jewellery smykker maria calderara", sum(p["group"] == s for p in jew))
    add("gifts", "/collections/gifts/", "gift gifts gave gaver")
    add("find my size", SIZE_URL, "size sizes størrelse fit chart")
    add("fit & fibre guide", GUIDE, "fit fibre fibres guide size størrelse care wool silk")
    add("delivery & returns", "/pages/shipping-returns/", "delivery shipping returns return exchange posten")
    return out


def index(products, best):
    """Return the list written to dist/search-index.json (format in CONTRACTS.md): products in catalogue order, then
    collection and page entries."""
    return [_product_row(p) for p in products] + categories(products)


# --------------------------------------------------------------------------- markup

POPULAR = [("/collections/camisoles/", "camisoles"), ("/collections/long-sleeve-tops/", "long-sleeve tops"),
           ("/collections/silk-underwear/", "pure silk"), ("/collections/wool-silk-85-15/", "85% wool · 15% silk"),
           (SIZE_URL, "find my size"), ("/collections/gifts/", "gifts")]


def _form(id_):
    return (f'<form class="srch-form" role="search" action="/search/" data-search-form>'
            f'<label class="sr-only" for="{id_}">Search the shop</label>'
            f'<input class="srch-q" id="{id_}" type="search" name="q" placeholder="{PLACEHOLDER}" autocomplete="off" '
            f'autocapitalize="off" spellcheck="false" enterkeyhint="search">'
            f'<button class="icon-btn" type="submit" aria-label="Search">{ICONS["search"]}</button></form>')


def _chip(href, text):
    size = " data-open-size" if href == SIZE_URL else ""
    return f'<li><a class="chip" href="{href}"{size}>{text}</a></li>'


def _styles():
    return "".join(_chip(f"/collections/{s}/", f'{STYLE_SHORT[s]} <span class="n">{n}</span>' if (n := shell._COUNTS.get("styles", {}).get(s)) else STYLE_SHORT[s])
                   for s in UNDERWEAR_STYLES)


def _none(extra=""):
    """Zero results (§2.6): message (JS fills in the query from data-t), the 7 style links, the finder, [bestsellers],
    the contact line. With JS off (and with no query) it reads "Try a style, or browse:"."""
    return (f'<div class="srch-none"><p class="srch-msg" data-t="nothing found for &#39;%s&#39;. Try a style, or browse:">'
            f'Try a style, or browse:</p><ul class="chips">{_styles()}</ul>'
            f'<p class="srch-fr"><a href="/#feels-right">which one feels right?</a></p>{extra}'
            f'<div class="srch-ct small"><p>Still looking? Write to us:</p>{shell.copy_email()}<p>{HOURS}</p></div></div>')


# Row and card templates for 30-search.js: {x} is filled with escaped text, {X} (capital) with markup it builds.
# An empty data-x hides the card's bestseller tag or colour line (70-search.css).
CHIP = '<template id="srch-chip"><li><a class="chip" href="{u}">{n}{C}</a></li></template>'
ALL = '<template id="srch-all"><a class="btn btn--outline srch-all" href="{u}">See all {n}</a></template>'
ROW = ('<template id="srch-row"><li><a class="srch-row" href="{u}"><img src="{i}" alt="" width="48" height="60" loading="lazy">'
       '<span><b>{n}</b>{m}</span><span class="num">{p}</span></a></li></template>')
CARD = ('<template id="srch-card"><article class="card"><a class="card__link" href="{u}"><span class="card__media {f}">'
        '<img src="{i}" alt="{a}" loading="lazy"><span class="card__tag" data-x="{b}">bestseller</span></span>'
        '<span class="card__name">{n}</span><span class="card__meta">{m}</span><span class="card__price">{p}</span>'
        '<span class="card__cols" data-x="{c}">{c} colours<span class="card__dots" aria-hidden="true">{D}</span></span></a></article></template>')


def overlay():
    """The fallback's six bestseller rows ([data-best]) are filled by 30-search.js from the index the first time it shows,
    so pages carry no extra markup for them."""
    pop = "".join(_chip(h, t) for h, t in POPULAR)
    best = '<h3 class="srch-bh">bestsellers</h3><ul class="srch-rows" data-best></ul>'
    return f'''<div class="dlg dlg--top srch" id="search" role="dialog" aria-modal="true" aria-labelledby="srch-h" hidden>
<div class="dlg__head"><h2 id="srch-h">search</h2><button class="icon-btn" type="button" data-dlg-close aria-label="Close search">{ICONS["close"]}</button></div>
<div class="dlg__body">{_form("srch-q")}
<div class="srch-pre"><h3>popular</h3><ul class="chips">{pop}</ul>
<div class="srch-rv" hidden><h3>recently viewed</h3><div></div></div></div>
<div class="srch-res" id="results" aria-live="polite"></div>
{_none(best).replace('class="srch-none"', 'class="srch-none" hidden', 1)}{ROW}{CHIP}{ALL}
</div></div>'''


def build(products, best):
    cards = shell.grid("".join(shell.card(p) for p in best[:6]))
    body = f'''<div class="wrap sec sec--first srch-page" id="srch-page">
<h1>search</h1>
{_form("srch-pq")}
<p class="srch-count small" aria-live="polite"></p>
<ul class="chips srch-cats" hidden></ul>
<div class="grid srch-grid" hidden></div>
<script>/^#q-/.test(location.hash)&&document.documentElement.classList.add("srch-pending")</script>
{_none(f'<h2 class="srch-best">bestsellers</h2>{cards}')}{CARD}
</div>'''
    shell.page("/search/", "Search | Closetoskin",
               "Search Closetoskin: wool & silk and pure silk underwear, woven leather bags made in Italy and jewellery by Maria Calderara.",
               body, index=False)
