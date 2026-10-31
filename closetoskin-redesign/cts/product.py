"""Product pages: all 107 PDPs (spec §3.3, F3, F4, F10, F14, F15). Owner: WP1 product.

One page per product at p["url"]. Front end: src/js/50-product.js (buy form, gallery, sticky bar, complete the line)
and src/js/55-recent.js (recently viewed). Styles: src/css/50-product.css.
Nothing here states stock, reviews, fit claims or discounts (F2, §8.2).
"""
import json
import re

from . import config as C
from . import data as D
from .imagery import ART, art, art_preload, frame_cls
from .shell import (ORG_LD, SHIP_LD, accordion, card, cart_base, colour_slug, crumbs, e, grid,
                    img_url, money, page, picture)

SMALL = 600                     # sources narrower than this render contained at natural width, ordered last (F4)
TOPS = ("camisoles", "tank-tops", "short-sleeve-tops", "long-sleeve-tops", "bodysuits")
NO_RECS = ("/12.png", "/13.png", "/70.png")   # off-palette shots stay on their own PDPs (§5)
MAIN_ART = {"1272h-p": "jewel-pearls", "3582h-p": "jewel-pendant"}   # §5: graded crops, once WP6 has made them
HOURS = C.HOURS.replace(" CET", "")
GUIDE_SIZE = "/pages/wool-silk-guide/#size"
# `sizes` per frame class. A 4:5 cover of a square source shows it at 1.25x the frame width; the crop classes (§5, from
# imagery.frame_cls) enlarge it further to hide baked bars: crop-x 1.39x, crop-y 1.74x (PDP: CSS scale; cards: 15-card.css).
GAL_SIZES = {"": "(max-width:1023px) 125vw, 800px", "crop-x": "(max-width:1023px) 140vw, 800px",
             "crop-y": "(max-width:1023px) 175vw, 800px"}
# cards render 384px wide in the 1200px grid (shell.card defaults to 380px and ignores the crop classes)
CARD_SIZES = {"": "(max-width:1023px) 50vw, 400px", "crop-x": "(max-width:1023px) 70vw, 540px",
              "crop-y": "(max-width:1023px) 90vw, 680px"}


def _json(x):
    return e(json.dumps(x, separators=(",", ":")))


def _list(items):
    return items[0] if len(items) == 1 else ", ".join(items[:-1]) + " and " + items[-1]


def _email(after):
    """Address, then text, then [Copy email] (F18): "info@… · Mon–Fri 08–16 [Copy email]". Unlike shell.copy_email(), the
    address and the text after it share one inline run, so the flex gap of .copy doesn't split the sentence."""
    return (f'<span class="copy"><span><a href="mailto:{C.EMAIL}">{C.EMAIL}</a>{after}</span> '
            f'<button class="copy-btn" type="button" data-copy="{C.EMAIL}">Copy email</button></span>')


def _email_end(text):
    """A sentence that ends with the address ("… Write to us at info@closetoskin.com."), then [Copy email] (F18)."""
    return e(text).replace(f" {C.EMAIL}.", f' <a href="mailto:{C.EMAIL}">{C.EMAIL}</a>. '
                           f'<button class="copy-btn" type="button" data-copy="{C.EMAIL}">Copy email</button>')


# --------------------------------------------------------------------------- gallery (F4)


def _widths(im):
    return tuple(w for w in (360, 540, 720, 900, 1200) if w < im["w"]) + (im["w"],)


def _gal_sizes(fc):
    return GAL_SIZES.get(fc, GAL_SIZES[""])


def _art_main(p):
    name = MAIN_ART.get(p["handle"])
    if name in ART and (C.ROOT / "src/img" / f"{name}-{ART[name][2][-1]}.webp").exists():
        return name
    return None


def gallery(p):
    """Swipe track (phone) with thumbnails under it on desktop. Small sources go last, contained at natural width."""
    ims = sorted(enumerate(p["images"]), key=lambda t: t[1]["w"] < SMALL)
    n = len(ims)
    alt = D.alt_text(p)
    slides, thumbs = [], []
    art_name = _art_main(p)
    for j, (k, im) in enumerate(ims):
        a = alt if j == 0 else f"{alt}, view {j + 1}"
        small = im["w"] < SMALL
        fc = frame_cls(p, k)
        cls = "pdp-slide frame" + (" pdp-slide--s" if small else "") + (f" {fc}" if fc else "")
        if j == 0 and art_name:
            fc, cls = "", "pdp-slide frame"
            tag = art(art_name, a, GAL_SIZES[""], eager=True)
        elif small:   # one candidate, no srcset: the CSS box can never exceed the real pixels
            load = 'fetchpriority="high" loading="eager"' if j == 0 else 'loading="lazy"'
            tag = (f'<img src="{img_url(im, im["w"])}" width="{im["w"]}" height="{im["h"]}" alt="{e(a)}" {load} '
                   f'decoding="async">')
        else:
            tag = picture(im, a, _gal_sizes(fc), _widths(im), "high" if j == 0 else False)
        slides.append(f'<div class="{cls}">{tag}</div>')
        if n > 1:
            cur = ' aria-current="true"' if j == 0 else ""
            thumbs.append(f'<button class="pdp-thumb{" " + fc if fc else ""}" type="button" aria-label="Show image {j + 1} of {n}"{cur}>'
                          f'<img src="{img_url(im, 200)}" alt="" width="80" height="100" loading="lazy" decoding="async"></button>')
    if n > 1:
        track = (f'<div class="pdp-track" role="region" tabindex="0" aria-label="Images of {e(p["display"])}">{"".join(slides)}</div>'
                 f'<span class="pdp-count micro" aria-hidden="true"><span data-n>1</span> / {n}</span>')
        return (f'<div class="pdp-gal"><div class="pdp-view">{track}</div>'
                f'<div class="pdp-thumbs">{"".join(thumbs)}</div></div>')
    return f'<div class="pdp-gal pdp-gal--single"><div class="pdp-view"><div class="pdp-track">{"".join(slides)}</div></div></div>'


def _preload(p):
    if not p["images"]:
        return None
    name = _art_main(p)
    if name:
        return art_preload(name, GAL_SIZES[""])
    k, im = sorted(enumerate(p["images"]), key=lambda t: t[1]["w"] < SMALL)[0]
    if im["w"] < SMALL:
        u = img_url(im, im["w"])
        return u, f"{u} {im['w']}w", f"{im['w']}px"
    ws = _widths(im)   # same candidates and sizes as the <img>, so the preload is reused, not fetched twice
    return (img_url(im, ws[min(1, len(ws) - 1)]), ", ".join(f"{img_url(im, w)} {w}w" for w in ws),
            _gal_sizes(frame_cls(p, k)))


# --------------------------------------------------------------------------- buy stack


def _colours(p):
    if not p["colours"]:
        return ""
    chips = "".join(
        f'<input class="vh" type="radio" name="colour" id="pdp-c-{colour_slug(c)}" value="{e(c)}"{" checked" if k == 0 else ""}>'
        f'<label class="chip pdp-col" for="pdp-c-{colour_slug(c)}"><i style="background:{D.COLOURS.get(c, "#bbb")}"></i>{e(c)}</label>'
        for k, c in enumerate(p["colours"]))
    return (f'<fieldset class="pdp-fs"><legend>Colour — <span data-cname>{e(p["colours"][0])}</span></legend>'
            f'<div class="chips">{chips}</div></fieldset>')


def _sizes(p):
    chips = "".join(f'<input class="vh" type="radio" name="size" id="pdp-s-{s}" value="{s}"><label class="chip pdp-sz" for="pdp-s-{s}">{s}</label>'
                    for s in p["sizes"])
    return (f'<fieldset class="pdp-fs pdp-fs--size" id="size-fs"><legend>Size — <span data-sname>choose your size</span></legend>'
            f'<a class="pdp-fms" href="{GUIDE_SIZE}" data-open-size>Find my size</a><div class="chips">{chips}</div>'
            f'<p class="pdp-msg small" id="size-msg" aria-live="assertive"></p></fieldset>')


def _facts(p):
    under = p["cat"] == "underwear"
    pre, nojs = D.DELIVERY_FACT_NOJS.split("estimated ")
    ask = "Not sure of your size?" if under else "Questions?"
    return (f'<ul class="pdp-facts small">'
            f'<li>{e(pre)}estimated <span data-eta>{e(nojs)}</span></li>'
            f'<li>{e(D.RETURN_FACT_UNDERWEAR if under else D.RETURN_FACT_OTHER)}</li>'
            f'<li>{ask} {_email(" · " + HOURS)}</li></ul>')


def description(p, products):
    """Visible description (list of paragraphs/blocks as HTML) and its plain text for the Product LD."""
    if p["cat"] == "underwear":
        text = [D.FIBRES[p["fibre"]]["sentence"], D.GARMENT_COPY[p["style"]]]
        html = [e(t) for t in text]
        garments = []
        for x in products:
            if x is not p and x["cat"] == "underwear" and x["line"] == p["line"]:
                g = D.SHORT_STYLE[x["style"]]
                g = g if x["style"] in D.PLURAL_GARMENTS else ("an " if g[0] in "aeiou" else "a ") + g
                if g not in garments:
                    garments.append(g)
        if garments:
            also = _list(garments)
            text.append(f'Part of the {p["line"]} line, also as {also}.')
            html.append(f'Part of the <a href="/collections/{D.line_slug(p["line"])}/">{e(p["line"])} line</a>, also as {e(also)}.')
        return f'<p>{" ".join(html)}</p>', " ".join(text)
    if p["cat"] == "handbags":
        hook = "Woven by hand in Italy, without a seam."
        facts = list(p["facts"])
        if p["colours"]:
            facts.append("Colours: " + ", ".join(p["colours"]))
        if not any("made in italy" in f.lower() for f in facts):
            facts.append("Made in Italy")
        items = "".join(f"<li>{e(f)}</li>" for f in facts)
        return f'<p>{hook}</p><ul class="pdp-list">{items}</ul>', " ".join([hook] + [f + "." for f in facts])
    # jewellery: tier sentence, then her facts (already de-duplicated against it in data.py)
    tier = D.TIER_SENTENCE[p["tier"]]
    if p["tier"] == "C":
        first = _email_end(tier)
        text = ""
    else:
        first, text = e(tier), tier
    facts = "".join(f"<li>{e(f)}</li>" for f in p["facts"])
    return f'<p>{first}</p>' + (f'<ul class="pdp-list">{facts}</ul>' if facts else ""), " ".join(
        [t for t in [text] + p["facts"] if t]) or p["display"]


def _scale(p):
    on = D.FIBRES[p["fibre"]]["scale"]
    segs = "".join(f'<i{" class=on" if k < on else ""}></i>' for k in range(4))
    return f'<span class="pdp-scale" aria-hidden="true">{segs}</span>{p["warmth"]}'


def accordions(p):
    under = p["cat"] == "underwear"
    policy = (f'<p>{e(D.POLICY_DELIVERY)}</p><p>{e(D.POLICY_RETURNS_UNDERWEAR if under else D.POLICY_RETURNS_OTHER)}</p>'
              f'<p>{_email_end(D.POLICY_ABROAD)}</p>'
              f'<p><a href="/pages/shipping-returns/">Delivery &amp; returns</a></p>')
    out = []
    if under:
        rows = [("composition", e(p["comp"])), ("warmth, by wool content", _scale(p)),
                ("colours", e(", ".join(p["colours"]))), ("sizes", ", ".join(p["sizes"])), ("style", e(p["code"]))]
        out.append(accordion("details", '<dl class="pdp-dl">' + "".join(
            f'<dt class="label">{k}</dt><dd>{v}</dd>' for k, v in rows) + "</dl>"))
        cols = [i for i, s in enumerate(D.SIZE_COLS) if s in p["sizes"]]
        head = "".join(f'<th scope="col">{D.SIZE_COLS[i]}</th>' for i in cols)
        body = "".join(f'<tr><th scope="row">{c}</th>' + "".join(f"<td>{v[i]}</td>" for i in cols) + "</tr>"
                       for c, v in D.SIZE_CHART_FULL)
        out.append(accordion("size &amp; fit",
                             f'<div class="tbl-wrap pdp-tbl"><table class="tbl"><caption class="sr-only">Our sizes on other countries\' charts</caption>'
                             f'<thead><tr><th scope="col">country</th>{head}</tr></thead><tbody>{body}</tbody></table></div>'
                             f'<p class="pdp-make">We make S, M and L.</p>'
                             f'<a class="btn btn--outline" href="{GUIDE_SIZE}" data-open-size>Find my size</a>'))
        fibre = "silk" if p["fibre"] == "silk" else "wool &amp; silk"
        out.append(accordion("care", f'<p>Care: follow the label in your garment.</p>'
                                     f'<p><a href="/pages/wool-silk-guide/#care">General advice for {fibre}</a></p>'))
    out.append(accordion("delivery &amp; returns", policy))
    return '<div class="pdp-acc">' + "".join(out) + "</div>"


def _share(p):
    url = C.SITE_URL + p["url"]
    label, text = ("Send a hint", f"I'd love this: {p['display']} – {url}") if C.SEASON else ("Share", url)
    return (f'<p class="pdp-share">{label}: <button class="btn-text" type="button" data-copy="{e(text)}" '
            f'data-done="Link copied">Copy link</button></p>')


def buy(p, products):
    under = p["cat"] == "underwear"
    code = "" if p["cat"] == "handbags" else f'<p class="micro pdp-code">style {e(p["code"])}</p>'
    fact = (f'<p class="small">{e(p["comp"])} · warmth, by wool content: {p["warmth"]}</p>' if under else
            f'<p class="small">{e(D.card_meta(p))}</p>' if p["cat"] == "handbags" else "")
    label = "Choose your size" if under else f"Add to cart · {money(p['price'])}"
    shop = C.SHOP_URL + p["url"].rstrip("/")   # without JS the form opens the product on the live shop
    form = (f'<form class="pdp-form" id="atc-form" action="{shop}" method="get" data-h="{e(p["handle"])}" '
            f'data-item="{_json(cart_base(p))}">{_colours(p)}{_sizes(p) if under else ""}'
            f'<button class="btn btn--block" id="atc-main" type="submit">{label}</button></form>')
    desc, _ = description(p, products)
    return (f'<h1 class="pdp-name">{e(p["display"])}</h1>{code}'
            f'<p class="pdp-price"><span class="num" data-price>{money(p["price"])}</span><span class="micro"> · incl. 25% VAT</span></p>'
            f'{fact}{form}{_facts(p)}<div class="pdp-desc long">{desc}</div>{accordions(p)}{_share(p)}')


def sticky_bar(p):
    """Phone bar (F14): hidden with `hidden` + `inert` until #atc-main has scrolled away; hidden while a dialog is open."""
    if p["cat"] == "underwear":
        c = p["colours"][0] if p["colours"] else ""
        sz = "".join(f'<button class="chip" type="button" aria-pressed="false" data-s="{s}">{s}</button>' for s in p["sizes"])
        inner = (f'<button class="pdp-bc small" type="button" data-to-colour><i style="background:{D.COLOURS.get(c, "#bbb")}"></i>'
                 f'<span><span class="sr-only">Colour: </span><span data-cname>{e(c)}</span></span></button>'
                 f'<div class="chips" role="group" aria-label="Size">{sz}</div>'
                 f'<button class="btn" type="button" data-bar-atc>Choose size</button>')
    else:
        inner = (f'<p class="pdp-bc small"><span>{e(p["display"])}</span><span class="num" data-price>{money(p["price"])}</span></p>'
                 f'<button class="btn" type="button" data-bar-atc>Add to cart</button>')
    return f'<div class="pdp-bar" id="pdp-bar" hidden inert>{inner}</div>'


# --------------------------------------------------------------------------- complete the line (F10), recommendations


def line_pieces(p, products):
    """Up to 4 other pieces of the same line, complements first (bottoms and knits for a top, tops for the rest)."""
    if p["cat"] != "underwear":
        return []
    line = [x for x in products if x is not p and x["cat"] == "underwear" and x["line"] == p["line"]]
    if p["group"] in TOPS:
        order = ["leggings-briefs", "cardigans-boleros"]
    elif p["group"] == "leggings-briefs":
        order = ["long-sleeve-tops", "short-sleeve-tops", "tank-tops", "camisoles", "bodysuits", "cardigans-boleros"]
    else:
        order = ["camisoles", "tank-tops", "short-sleeve-tops", "long-sleeve-tops", "bodysuits", "leggings-briefs"]
    rank = lambda x: (order.index(x["group"]) if x["group"] in order else len(order), x["i"])
    return sorted(line, key=rank)[:4]


def complete_line(p, products):
    """F10. Rendered `hidden`: it only works with JS (50-product.js shows it)."""
    others = line_pieces(p, products)
    if not others:
        return ""
    c0 = p["colours"][0] if p["colours"] else ""
    rows = []
    for k, x in enumerate([p] + others):
        note = ""
        if c0 not in x["colours"] and x["colours"]:
            first = x["colours"][0].lower()
            note = f" — {first} only" if len(x["colours"]) == 1 else f" — in {first}"
        im = x["images"][0] if x["images"] else None
        thumb = f'<img src="{img_url(im, 160)}" alt="" width="56" height="70" loading="lazy" decoding="async">' if im else "<span></span>"
        rows.append(f'<li data-item="{_json(cart_base(x))}"><label class="pdp-cr">'
                    f'<input type="checkbox" name="piece" value="{e(x["handle"])}"{" checked" if k == 0 else ""}>{thumb}'
                    f'<span>{e(x["display"])}<span class="pdp-note small">{e(note)}</span></span>'
                    f'<span class="num">{money(x["price"]).replace(" ", "&nbsp;")}</span></label></li>')
    opts = "".join(f"<option>{s}</option>" for s in p["sizes"])
    return (f'<section class="wrap sec pdp-ctl" id="ctl" aria-labelledby="ctl-h" hidden><div class="sec__head"><h2 id="ctl-h">complete the line</h2>'
            f'<p>Choose your size once.</p></div><ul class="pdp-cl">{"".join(rows)}</ul>'
            f'<div class="pdp-act"><label for="ctl-size">Your size</label>'
            f'<select class="input" id="ctl-size"><option value="">Choose</option>{opts}</select>'
            f'<button class="btn" type="button" id="ctl-add">Add 1 piece to cart · {money(p["price"])}</button>'
            f'<p class="pdp-msg small" id="ctl-msg" aria-live="assertive"></p></div></section>')


def photo(im):
    """Same photo, re-uploaded: Shopify adds "_<number>" or "_<uuid>" to the file name (1273H / 1278H, A.png / A_12d5…)."""
    return re.sub(r"_(\d{9,}|[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12})(?=[._])", "", im["src"].rsplit("/", 1)[-1])


def _rec_ok(x, p, used):
    im = x["images"][0]["src"] if x["images"] else ""
    return (x is not p and im and photo(x["images"][0]) not in used and not im.endswith(NO_RECS)
            and not x["code"].upper().startswith("1R058")                 # one group shot, uploaded per piece
            and not (p["tier"] in ("B", "C") and x["tier"] == "A"))      # no Venice on tier B/C pages


def recommendations(p, products, exclude=()):
    """"you may also like": same style in other lines (nearest fibre first), then same fibre. 4 cards."""
    used = {photo(im) for im in p["images"]}
    pool = [x for x in products if x["cat"] == p["cat"] and x not in exclude and _rec_ok(x, p, used)]
    if p["cat"] == "underwear":
        pool = [x for x in pool if x["line"] != p["line"]]
        sc = lambda x: abs(D.FIBRES[x["fibre"]]["scale"] - D.FIBRES[p["fibre"]]["scale"])
        key = lambda x: ((0, sc(x), x["style"] != p["style"], x["i"]) if x["group"] == p["group"]
                         else (1, x["fibre"] != p["fibre"], sc(x), x["i"]))
    elif p["cat"] == "accessories":
        key = lambda x: (x["group"] != p["group"], x["tier"] != p["tier"], x["i"])
    else:
        key = lambda x: x["i"]
    out, seen = [], set(used)
    for x in sorted(pool, key=key):
        if photo(x["images"][0]) not in seen:
            out.append(x)
            seen.add(photo(x["images"][0]))
        if len(out) == 4:
            break
    return out


# --------------------------------------------------------------------------- page


def _trail(p):
    if p["cat"] == "underwear":
        return [("home", "/"), ("underwear", "/collections/underwear/"),
                (D.STYLE_SHORT[p["group"]], f"/collections/{p['group']}/"), (p["display"], None)], "/collections/underwear/"
    if p["cat"] == "handbags":
        return [("home", "/"), ("handbags", "/collections/handbags/"), (p["display"], None)], "/collections/handbags/"
    return [("home", "/"), ("jewellery", "/collections/accessories/"),
            (D.JEWELLERY_TYPES[p["group"]][2], f"/collections/{p['group']}/"), (p["display"], None)], "/collections/accessories/"


def product_ld(p, text):
    url = C.SITE_URL + p["url"]
    offers = [{"@type": "Offer", "url": url, "sku": str(v["id"]),
               "name": " / ".join(x for x in (v["colour"], v["size"]) if x) or p["name"],
               "price": f'{v["price"]:.2f}', "priceCurrency": "NOK",
               "availability": "https://schema.org/" + ("InStock" if v["available"] else "OutOfStock"),
               "itemCondition": "https://schema.org/NewCondition", "seller": {"@id": C.SITE_URL + "/#org"},
               "shippingDetails": SHIP_LD, "hasMerchantReturnPolicy": ORG_LD["hasMerchantReturnPolicy"]}
              for v in p["variants"]]
    ld = {"@context": "https://schema.org", "@type": "Product", "name": p["name"], "url": url, "sku": p["code"],
          "description": text, "image": [img_url(im, min(im["w"], 1200)) for im in p["images"]],
          "category": {"underwear": "Underwear", "handbags": "Handbags"}.get(p["cat"], "Jewellery"), "offers": offers}
    if p["tier"] in ("A", "B"):
        ld["brand"] = {"@type": "Brand", "name": "Maria Calderara"}
    if p["comp"]:
        ld["material"] = p["comp"]
    elif p["cat"] == "handbags":
        ld["material"] = "Woven leather"
    if p["colours"]:
        ld["color"] = ", ".join(p["colours"])
    return ld


def _meta(p):
    price = money(p["price"])
    if p["cat"] == "underwear":
        title = f'{p["display"]} in {p["comp"]} | Closetoskin'
        desc = (f'{p["display"]} in {p["comp"]}; warmth, by wool content: {p["warmth"]}. Colours: {", ".join(p["colours"])}. '
                f'Sizes {", ".join(p["sizes"])}. {price}. {D.SHIP_META}.')
    elif p["cat"] == "handbags":
        title = f'{p["display"]}, made in Italy | Closetoskin'
        cols = f' Colours: {", ".join(p["colours"])}.' if p["colours"] else ""
        desc = f'{p["display"]}. Woven by hand in Italy, without a seam.{cols} {price}. {D.SHIP_META}.'
    else:
        title = f'{p["name"]} | Closetoskin'
        tier = f' {D.TIER_SENTENCE[p["tier"]]}' if p["tier"] in ("A", "B") else ""
        desc = f'{p["display"]}, style {p["code"]}.{tier} {price}. {D.SHIP_META}.'
    return title, desc


def build_one(p, products):
    trail, active = _trail(p)
    nav, bc_ld = crumbs(trail)
    pieces = line_pieces(p, products)
    _, text = description(p, products)
    recs = recommendations(p, products, exclude=pieces)
    rec_html = (f'<section class="wrap sec pdp-recs" aria-labelledby="recs-h"><h2 id="recs-h">you may also like</h2>'
                f'{grid("".join(card(x, sizes=CARD_SIZES.get(frame_cls(x, 0), CARD_SIZES[""])) for x in recs))}</section>') if recs else ""
    single = " pdp--single" if len(p["images"]) < 2 else ""
    body = (f'{nav}<div class="wrap pdp{single}">{gallery(p)}<div class="pdp-buy">{buy(p, products)}</div></div>'
            f'{complete_line(p, products)}{rec_html}'
            f'<section class="wrap sec" id="pdp-rv" hidden></section>{sticky_bar(p)}')
    title, desc = _meta(p)
    og = img_url(p["images"][0], min(p["images"][0]["w"], 1200)) if p["images"] else None
    page(p["url"], title, desc, body, active, ld=[product_ld(p, text), bc_ld], og_image=og, preload=_preload(p),
         size=p["cat"] == "underwear", cls="pdp-page")


def build(products, best):
    for p in products:
        build_one(p, products)
