"""Home page (spec §3.1) and the "which one feels right?" finder (F11), which the guide reuses.
Owner: WP5 home & pages. Behaviour: src/js/60-home.js. Styles: src/css/30-home.css.

Every count and price is computed from the catalogue. No image file (or source photo) appears twice on the page:
`_Used` raises at build time on a repeat (spec §5)."""
import json

from . import config as C
from . import shell
from .data import (UNDERWEAR_STYLES, STYLE_SHORT, FIBRES, FIBRE_ORDER, COLOURS, HOME_TITLE, HOME_META, alt_text)
from .imagery import ART, art, art_src, art_preload
from .shell import e, money, card, bf

# her six bestsellers in the order of spec §3.1.3
BEST_ORDER = ["ilary-ml-neckline", "fiordaliso_sl", "arianna_ss-top", "909-04-ml", "emily_ss", "sara-sl_body"]
JEWELS = ["1S051", "1S403B", "1S055B"]        # tier A only; never 1S125N on home (STOCKMAN label)
TILES = {"camisoles": "tile-camisoles", "tank-tops": "tile-tank-tops", "short-sleeve-tops": "tile-short-sleeve",
         "long-sleeve-tops": "tile-long-sleeve", "bodysuits": "tile-bodysuits", "cardigans-boleros": "tile-cardigans",
         "leggings-briefs": "tile-leggings"}
# source photo of each art crop, so a crop never repeats a catalogue photo on the same page (spec §5)
ART_SOURCE = {"hero-desktop": "A8", "hero-phone": "A8", "about-hands": "A8", "bags-feature": "A1", "story-weave": "A1",
              "jewel-lead": "A7", "tile-camisoles": "25.png", "tile-tank-tops": "24.png", "tile-short-sleeve": "53.png",
              "tile-long-sleeve": "21.png", "tile-bodysuits": "65.png", "tile-cardigans": "27.png", "tile-leggings": "69.png",
              "story-knit": "30.png", "story-lace-40": "40.png"}
HERO_SIZES = {"hero-phone": "(max-width:1023px) calc(100vw - 40px), 1px", "hero-desktop": "(min-width:1024px) 480px, 1px"}


class _Used:
    """Per-page set of image sources; a repeat is a build error."""

    def __init__(self, page):
        self.page, self.seen = page, set()

    def __call__(self, key):
        if key in self.seen:
            raise ValueError(f"{self.page}: image {key} appears twice on the page")
        self.seen.add(key)

    def card(self, p):
        if p["images"]:
            self(p["images"][0]["src"].rsplit("/", 1)[-1].split("?")[0])
        return p

    def art(self, name):
        self(ART_SOURCE.get(name, name))
        return name


# --------------------------------------------------------------------------- finder (F11)

COLD = [("always", "Always"), ("sometimes", "Sometimes"), ("rarely", "Rarely")]
COVER = [("camisoles", "Thin straps"), ("tank-tops", "Wider straps"), ("short-sleeve-tops", "Short sleeves"),
         ("long-sleeve-tops", "Long sleeves"), ("bodysuits", "A bodysuit")]
WARM_PREF = {"always": ["warmest", "warm", "medium", "light"], "sometimes": ["warm", "medium", "warmest", "light"],
             "rarely": ["light", "medium", "warm", "warmest"]}
_BY_WARMTH = {FIBRES[k]["warmth"]: k for k in FIBRE_ORDER}
PREF = {c: [_BY_WARMTH[w] for w in ws] for c, ws in WARM_PREF.items()}      # the same order, as fibre keys
SHORT = {"8515": "85/15", "7030": "70/30", "cws": "cotton, wool & silk", "silk": "pure silk"}


def rank(products, cold, group):
    """Items in the group, by the index of their warmth in PREF[cold], then price (then catalogue order); take 2.
    60-home.js runs the same sort on the same items (a stable sort over items in catalogue order)."""
    pref = PREF[cold]
    pool = [p for p in products if p["cat"] == "underwear" and p["group"] == group]
    return sorted(pool, key=lambda p: (pref.index(p["fibre"]), p["price"], p["i"]))[:2]


def finder_data(products):
    under = [p for p in products if p["cat"] == "underwear"]
    picks = {}
    for cold, _ in COLD:
        for g, _ in COVER:
            two = rank(products, cold, g)
            assert len(two) == 2 and all(p["group"] == g for p in two)
            for p in two:
                assert FIBRES[p["fibre"]]["reason"].startswith(p["comp"]), (p["handle"], p["comp"])
                picks[p["handle"]] = p
    groups = {}
    for g, _ in COVER:
        pool = [p for p in under if p["group"] == g]
        fibres = {p["fibre"] for p in pool}
        groups[g] = {"s": STYLE_SHORT[g], "c": {k: sum(p["fibre"] == k for p in pool) for k in FIBRE_ORDER},
                     "one": next(iter(fibres)) if len(fibres) == 1 else ""}
    items = []
    for p in sorted(picks.values(), key=lambda p: p["i"]):
        im = p["images"][0]
        items.append({"h": p["handle"], "t": p["display"], "p": p["price"], "w": p["fibre"], "g": p["group"],
                      "m": shell.img_url(im, 360), "mw": im["w"], "mh": im["h"], "a": alt_text(p),
                      "k": {c: COLOURS.get(c, "#bbb") for c in p["colours"]},
                      "vs": [[v["id"], v["colour"], v["size"], v["price"], int(v["available"])] for v in p["variants"]]})
    return {"pref": PREF, "f": {k: {"r": FIBRES[k]["reason"], "l": FIBRES[k]["label"], "s": SHORT[k]} for k in FIBRE_ORDER},
            "g": groups, "items": items}


def finder(products, size_href="/pages/wool-silk-guide/#size"):
    """The three-step finder. Steps 2 and 3 appear after the previous answer (60-home.js); results go in [data-out]."""
    def step(key, q, opts):
        btns = "".join(f'<button class="chip" type="button" aria-pressed="false" data-v="{k}">{t}</button>' for k, t in opts)
        return (f'<div class="home-step" data-step="{key}" role="group" aria-labelledby="fq-{key}"{" hidden" if key != "cold" else ""}>'
                f'<h3 id="fq-{key}">{q}</h3><div class="chips">{btns}</div></div>')
    sizes = "".join(f'<input class="vh" type="radio" name="size" id="fs-{s}" value="{s}"><label class="chip" for="fs-{s}">{s}</label>'
                    for s in ("S", "M", "L"))
    # ASCII-only JSON (\u escapes): the review copy writes non-ASCII on its entry page as HTML character references,
    # which a <script type="application/json"> would keep literally ("85% wool &#xb7; 15% silk")
    blob = json.dumps(finder_data(products), separators=(",", ":")).replace("</", "<\\/")
    return f'''<form class="home-finder" data-finder data-size-target action="#" aria-label="which one feels right?" hidden>
<p class="home-lead long">Not sure? Three questions, and we'll show you where to start.</p>
{step("cold", "do you feel the cold?", COLD)}
{step("cover", "how much coverage do you like?", COVER)}
<div class="home-step" data-step="size" role="group" aria-labelledby="fq-size" hidden><h3 id="fq-size">your size</h3>
<div class="chips">{sizes}<a class="btn-text" href="{size_href}" data-finder-size>Find my size</a></div></div>
<div class="home-out" data-out aria-live="polite"></div>
<script type="application/json" id="finder-data">{blob}</script>
</form>'''


def fibre_cards(products):
    """Four text-only fibre cards (§3.1.5) with counts and from-prices computed from the catalogue."""
    under = [p for p in products if p["cat"] == "underwear"]
    out = []
    for k in FIBRE_ORDER:
        f, pool = FIBRES[k], [p for p in under if p["fibre"] == k]
        scale = "".join('<i class="on"></i>' if i < f["scale"] else "<i></i>" for i in range(4))
        out.append(f'<li><a class="card__link home-fc" href="/collections/{f["slug"]}/"><span class="home-num num">{f["numeral"]}</span>'
                   f'<h3>{e(f["name"])}</h3><p class="small">{f["sentence"]}</p>'
                   f'<span class="small">{len(pool)} pieces · from {money(min(p["price"] for p in pool)).replace(" ", "&nbsp;")}</span>'
                   f'<span class="home-sc" role="img" aria-label="warmth {f["scale"]} of 4, by wool content">{scale}</span></a></li>')
    return '<p class="label center">warmth, by wool content</p><ul class="home-fcs">' + "".join(out) + "</ul>"


# --------------------------------------------------------------------------- page sections


def _hero(used, products):
    used.art("hero-desktop")       # hero-phone is the same A8 photo in the same slot (art direction), shown instead of it
    srcset = lambda n: ", ".join(f"{art_src(n, w)} {w}w" for w in ART[n][2])
    dw = ART["hero-desktop"][2][-1]
    dh = round(dw * ART["hero-desktop"][1] / ART["hero-desktop"][0])
    pw = ART["hero-phone"][2][-1]
    cam = min(p["price"] for p in products if p["group"] == "camisoles")
    chips = [("camisoles", "camisoles"), ("tank-tops", "tank tops"), ("long-sleeve-tops", "long sleeves"),
             ("bodysuits", "bodysuits"), ("underwear", "all underwear")]
    nav = "".join(f'<li><a class="chip" href="/collections/{s}/">{t}</a></li>' for s, t in chips)
    return f'''<section class="home-hero wrap">
<div class="frame home-fit"><picture>
<source media="(min-width:1024px)" srcset="{srcset("hero-desktop")}" sizes="{HERO_SIZES["hero-desktop"]}" width="{dw}" height="{dh}">
<img src="{art_src("hero-phone")}" srcset="{srcset("hero-phone")}" sizes="{HERO_SIZES["hero-phone"]}" width="{pw}" height="{pw}" alt="A woman wearing an ivory fine-knit camisole with a lace neckline" fetchpriority="high" loading="eager" decoding="async">
</picture></div>
<div>
<h1 class="display">that feeling of <span class="ink">silk</span> against the body</h1>
<p class="home-sub long" style="--i:1">Fine-knit underwear in wool &amp; silk and pure silk<span class="home-desk">, made to be worn close to the skin</span>. Camisoles from {money(cam)}.</p>
<p class="home-act" style="--i:2"><a class="btn" href="/collections/underwear/">Shop underwear</a><a class="btn-text" href="#feels-right">Which one feels right?</a></p>
<nav aria-label="Shop by style" style="--i:3"><ul class="home-row">{nav}</ul></nav>
</div>
</section>'''


def _best(used, best, products):
    by = {p["handle"]: p for p in products}
    six = [by[h] for h in BEST_ORDER if h in by and by[h] in best] + [p for p in best if p["handle"] not in BEST_ORDER]
    cards = "".join(card(used.card(p), sizes="(max-width:1023px) 50vw, 380px") for p in six[:6])
    return f'''<section class="sec sec--first home-s" aria-labelledby="h-best"><div class="wrap">
<h2 class="center sec__head" id="h-best">shop our bestsellers</h2>
<div class="grid home-best">{cards}</div>
<p class="home-more center"><a class="btn btn--outline" href="/collections/bestsellers/">View all</a></p>
</div></section>'''


def _styles(used, products):
    tiles = ""
    for slug, name in TILES.items():
        n = sum(p["group"] == slug for p in products if p["cat"] == "underwear")
        img = art(used.art(name), "", "(max-width:699px) 40vw, (max-width:1023px) 30vw, 282px")
        tiles += (f'<li><a class="card__link" href="/collections/{slug}/"><span class="card__media home-r34">{img}</span>'
                  f'<h3>{STYLE_SHORT[slug]}</h3><span class="small">{n} pieces</span></a></li>')
    arrows = [f'<button class="chip home-arr" type="button" data-tiles="{d}" aria-label="{t} styles">{shell.ICONS[i]}</button>'
              for d, t, i in (("-1", "Previous", "back"), ("1", "Next", "chevron"))]
    return f'''<section class="sec home-s" aria-labelledby="h-style"><div class="wrap">
<div class="center sec__head"><h2 id="h-style">shop by style</h2><p>From thin straps to long sleeves, bodysuits to cardigans.</p></div>
<ul class="home-row home-scroll" data-tile-track>{tiles}</ul>
<p class="home-more center">{arrows[0]}<a class="btn btn--outline" href="/collections/underwear/">Shop all underwear</a>{arrows[1]}</p>
</div></section>'''


def _feels(products):
    return f'''<section class="sec home-s" id="feels-right" aria-labelledby="h-feels"><div class="wrap">
<div class="center sec__head"><h2 id="h-feels">which one feels right?</h2><p>warmth from the wool, softness from the silk. Four blends, from the most wool to pure silk.</p></div>
{fibre_cards(products)}
{finder(products)}
</div></section>'''


APART = [("natural materials of good quality.", "Wool, silk and cotton next to the skin. Every piece lists its exact blend."),
         ("a simple design.", "Fine knits in black, ivory, grey and a few soft colours, easy to wear every day."),
         ("superior craftsmanship and fit.", "Leather woven by hand in Italy, without a single side seam.")]
STARTED = ("Closetoskin was founded in 2009, from a passion for beautiful things which are natural and long-lasting. "
           "We are a group of friends who studied in London, children of the Caribbean sea, and our greatest passion is "
           "to float in its waters.")
ABOUT_LINES = ["it's about naturalness", "it's about feeling wonderful in whatever you are wearing/doing",
               "it's about luxury, quality, simplicity and style", "it's about giving the perfect, unforgettable gift",
               "it's about living"]
SLOGAN = "⬩ a concept, a philosophy, a lifestyle, an aesthetic and a style ⬩"


def apart_cols(heading_tag="h3", imgs=""):
    return '<ul class="home-apart">' + "".join(
        f'<li>{imgs[i] if imgs else ""}<{heading_tag}>{h}</{heading_tag}><p>{s}</p></li>' for i, (h, s) in enumerate(APART)) + "</ul>"


def _story():
    return f'''<section class="sec home-s" aria-labelledby="h-start"><div class="wrap narrow center">
<h2 id="h-start">how we started</h2>
<p class="home-story long">{STARTED}</p></div>
<div class="wrap"><h2 class="center sec__head" id="h-apart">what sets us apart</h2>{apart_cols()}</div>
</section>'''


def _band():
    lines = "".join(f"<li>{e(t)}</li>" for t in ABOUT_LINES)
    return f'''<section class="band--taupe sec home-s" aria-labelledby="h-you"><div class="wrap center">
{bf("bf bf--mark bf--stone")}
<h2 id="h-you">it's about you</h2>
<ul class="statement home-lines" data-about-lines>{lines}</ul>
<p class="home-slogan home-sub">{SLOGAN}</p>
<a class="btn btn--taupe" href="/pages/about-us/">Read our story</a>
</div></section>'''


def _bags(used, products):
    bags = [p for p in products if p["cat"] == "handbags"]
    assert len(bags) == 5, "copy says five shapes"
    img = art(used.art("bags-feature"), "A dark brown hand-woven leather shopper", "(max-width:1023px) calc(100vw - 40px), 588px")
    return f'''<section class="sec home-s" aria-labelledby="h-bags"><div class="wrap home-split">
<div class="card__media">{img}</div>
<div><h2 id="h-bags">woven by hand in Italy</h2>
<p>Soft leather, hand-woven using the tubular method, so there are no side seams. Five shapes, from the slim pochette to the shopper.</p>
<p><a class="btn" href="/collections/handbags/">Shop handbags · from {money(min(p["price"] for p in bags))}</a></p></div>
</div></section>'''


def _jewellery(used, products):
    by = {p["code"]: p for p in products if p["cat"] == "accessories"}
    three = [by[c] for c in JEWELS]
    assert all(p["tier"] == "A" for p in three)
    lead = art(used.art("jewel-lead"), "Geometric fan-shaped earrings on a pale background", "(max-width:1023px) 30vw, 282px")
    cards = "".join(card(used.card(p), sizes="(max-width:699px) 42vw, (max-width:1023px) 30vw, 282px") for p in three)
    return f'''<section class="sec home-s" aria-labelledby="h-jewel"><div class="wrap">
<div class="center sec__head"><h2 id="h-jewel">jewellery by Maria Calderara</h2><p>Necklaces, bracelets, earrings and rings by the Italian designer, many of them handmade in Venice.</p></div>
<div class="home-row home-scroll"><div class="home-jwl"><div class="card__media">{lead}</div></div>{cards}</div>
<p class="home-more center"><a class="btn-text" href="/collections/accessories/">Shop jewellery</a></p>
</div></section>'''


def _gift(products):
    under = min(p["price"] for p in products if p["cat"] == "underwear")
    jew = min(p["price"] for p in products if p["cat"] == "accessories")
    bags = min(p["price"] for p in products if p["cat"] == "handbags")
    bands = [("u500", "under NOK 500", lambda x: x < 500), ("mid", "NOK 500–1,500", lambda x: 500 <= x <= 1500),
             ("o1500", "over NOK 1,500", lambda x: x > 1500)]
    tiles = "".join(f'<li><a class="card__link home-fc" href="/collections/gifts/#{k}"><h3>{t}</h3><span class="small">{sum(f(p["price"]) for p in products)} pieces</span></a></li>'
                    for k, t, f in bands)
    return f'''<section class="sec home-s home-gift-sec" aria-labelledby="h-gift"><div class="wrap center">
<h2 id="h-gift">the perfect, unforgettable gift</h2>
<p>Silk and wool from {money(under)}, jewellery from {money(jew)}, handbags from {money(bags)}. Free delivery in Norway.</p>
<ul class="home-gift">{tiles}</ul>
<a class="btn" href="/collections/gifts/">Find a gift</a>
</div></section>'''


def build(products, best):
    used = _Used("/")
    body = "\n".join([
        _hero(used, products),
        _best(used, best, products),
        _styles(used, products),
        _feels(products),
        _story(),
        _band(),
        _bags(used, products),
        _jewellery(used, products),
        _gift(products) if C.SEASON else "",
    ])
    site_ld = {"@context": "https://schema.org", "@type": "WebSite", "name": C.BRAND, "url": C.SITE_URL + "/",
               "inLanguage": "en", "publisher": {"@id": C.SITE_URL + "/#org"}}
    # art-directed hero: each breakpoint preloads only its own crop
    pre = [art_preload("hero-phone", "calc(100vw - 40px)") + ("(max-width:1023px)",),
           art_preload("hero-desktop", "480px") + ("(min-width:1024px)",)]
    shell.page("/", HOME_TITLE, HOME_META, body, active="", ld=[shell.ORG_LD, site_ld],
               og_image=C.SITE_URL + art_src("hero-desktop"), preload=pre,
               size=True, cls="home")
