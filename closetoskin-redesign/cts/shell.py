"""Page shell shared by every page: head, header (+ compact bar, mega panels, phone menu), footer,
logo, butterfly, icons, breadcrumb, product card, accordions, copy-email buttons. Spec §1–§2."""
import html
import json
import re

from . import config as C
from .config import BRAND, EMAIL, HOURS, ADDRESS, SITE_URL, CDN
from .data import (UNDERWEAR_STYLES, STYLE_SHORT, JEWELLERY_TYPES, FIBRES, FIBRE_ORDER, COLOURS, card_meta, alt_text)
from .imagery import frame_cls

e = lambda s: html.escape(str(s), quote=True)
SITEMAP = []          # indexable paths, written by assets.write_sitemap()


def money(n):
    n = float(n)
    return "NOK " + (f"{n:,.0f}" if n.is_integer() else f"{n:,.2f}")


def img_url(im, w):
    return f"{im['src']}?v={im['v']}&width={w}" if im.get("v") else f"{im['src']}?width={w}"


def picture(im, alt, sizes, widths=(360, 540, 720, 900), eager=False, cls=""):
    """Responsive <img> from a Shopify CDN image dict {src, v, w, h}. Never requests wider than the source."""
    if not im:
        return ""
    ws = [w for w in widths if w <= im["w"]] or [min(widths[0], im["w"])]
    srcset = ", ".join(f"{img_url(im, w)} {w}w" for w in ws)
    h = round(ws[-1] * im["h"] / im["w"])
    load = 'fetchpriority="high" loading="eager"' if eager == "high" else 'loading="eager"' if eager else 'loading="lazy"'
    c = f' class="{cls}"' if cls else ""
    return (f'<img src="{img_url(im, ws[min(1, len(ws) - 1)])}" srcset="{srcset}" sizes="{sizes}" width="{ws[-1]}" height="{h}" '
            f'alt="{e(alt)}" {load} decoding="async"{c}>')


# --------------------------------------------------------------------------- icons, logo, butterfly

_I = '<svg class="i" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.5" stroke-linecap="square" aria-hidden="true">'
ICONS = {
    "search": _I + '<circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg>',
    "bag": _I + '<path d="M5 8h14l-1 12H6L5 8Z"/><path d="M9 8V6a3 3 0 0 1 6 0v2"/></svg>',
    "menu": _I + '<path d="M4 7h16M4 12h16M4 17h16"/></svg>',
    "close": _I + '<path d="M6 6l12 12M18 6 6 18"/></svg>',
    "plus": _I + '<path d="M12 5v14M5 12h14"/></svg>',
    "minus": _I + '<path d="M5 12h14"/></svg>',
    "chevron": _I + '<path d="m9 6 6 6-6 6"/></svg>',
    "back": _I + '<path d="m15 6-6 6 6 6"/></svg>',
    "copy": _I + '<rect x="8" y="8" width="12" height="12"/><path d="M16 8V4H4v12h4"/></svg>',
    "check": _I + '<path d="m5 12 5 5 9-10"/></svg>',
}

_BF = (C.ROOT / "src/brand/butterfly.svg").read_text()
_BF_VIEWBOX = re.search(r'viewBox="([^"]+)"', _BF).group(1)
_BF_PATH = re.search(r'<path[^>]*\sd="([^"]+)"', _BF).group(1)
BUTTERFLY_PATH, BUTTERFLY_VIEWBOX = _BF_PATH, _BF_VIEWBOX
SYMBOLS = (f'<svg width="0" height="0" style="position:absolute" aria-hidden="true" focusable="false">'
           f'<symbol id="bf" viewBox="{_BF_VIEWBOX}"><path fill="currentColor" d="{_BF_PATH}"/></symbol></svg>')


def bf(cls="bf"):
    """One butterfly from the page symbol. Allowed uses only (spec §1.6): section mark, watermark, flight."""
    return f'<svg class="{cls}" aria-hidden="true" focusable="false"><use href="#bf"/></svg>'


def logo(light=False):
    n = "logo-light" if light else "logo"
    return (f'<img class="logo-img" src="/assets/img/{n}-360.webp" srcset="/assets/img/{n}-360.webp 360w, /assets/img/{n}-720.webp 720w" '
            f'sizes="{"150px" if light else "(max-width:1023px) 144px, 180px"}" width="180" height="35" alt="closetoskin">')


def copy_email(cls=""):
    """Email as text plus a [Copy email] button (F18). Never mailto-only."""
    return (f'<span class="copy {cls}"><a href="mailto:{EMAIL}">{EMAIL}</a> '
            f'<button class="copy-btn" type="button" data-copy="{EMAIL}">Copy email</button></span>')


# --------------------------------------------------------------------------- header, menu, footer

NAV = [("/collections/all/", "shop all"), ("/collections/underwear/", "underwear"), ("/collections/handbags/", "handbags"),
       ("/collections/accessories/", "jewellery"), ("/collections/gifts/", "gifts"), ("/pages/about-us/", "our story")]


def _style_counts():
    return _COUNTS.get("styles", {}), _COUNTS.get("fibres", {}), _COUNTS.get("jewellery", {})


_COUNTS = {}


def set_counts(products):
    """Called once by build.py so menus can show counts."""
    under = [p for p in products if p["cat"] == "underwear"]
    _COUNTS["styles"] = {s: sum(p["group"] == s for p in under) for s in UNDERWEAR_STYLES}
    _COUNTS["fibres"] = {k: sum(p["fibre"] == k for p in under) for k in FIBRE_ORDER}
    _COUNTS["jewellery"] = {s: sum(p["group"] == s for p in products if p["cat"] == "accessories") for s in JEWELLERY_TYPES}


def _mega_underwear():
    styles, fibres, _ = _style_counts()
    st = "".join(f'<li><a href="/collections/{s}/">{STYLE_SHORT[s]} <span class="n">{styles.get(s, "")}</span></a></li>' for s in UNDERWEAR_STYLES)
    fb = "".join(f'<li><a href="/collections/{FIBRES[k]["slug"]}/">{FIBRES[k]["label"]} <span class="n">({fibres.get(k, "")})</span></a></li>' for k in FIBRE_ORDER)
    help_ = ('<li><a href="/pages/wool-silk-guide/#size" data-open-size>find my size</a></li>'
             '<li><a href="/#feels-right">which one feels right?</a></li>'
             '<li><a href="/pages/wool-silk-guide/">fit &amp; fibre guide</a></li>'
             '<li><a href="/collections/bestsellers/">bestsellers</a></li>')
    return (f'<div class="mega" id="mega-underwear" hidden><div class="wrap mega__grid">'
            f'<div><p class="label">by style</p><ul>{st}</ul></div><div><p class="label">by fibre</p><ul>{fb}</ul></div>'
            f'<div><p class="label">help</p><ul>{help_}</ul></div></div></div>')


def _mega_jewellery():
    jw = "".join(f'<li><a href="/collections/{s}/">{v[2]}</a></li>' for s, v in JEWELLERY_TYPES.items())
    return (f'<div class="mega" id="mega-jewellery" hidden><div class="wrap mega__grid">'
            f'<div><p class="label">jewellery</p><ul><li><a href="/collections/accessories/">all jewellery</a></li>{jw}</ul></div></div></div>')


def _nav(active, compact=False):
    items = []
    for href, text in NAV:
        cur = ' aria-current="page"' if active == href else ""
        if not compact and text in ("underwear", "jewellery"):
            mid = "mega-" + text
            items.append(f'<li class="has-mega"><a href="{href}"{cur}>{text}</a><button class="mega-toggle" type="button" '
                         f'aria-expanded="false" aria-controls="{mid}" aria-label="{text} menu">{ICONS["chevron"]}</button></li>')
        else:
            items.append(f'<li><a href="{href}"{cur}>{text}</a></li>')
    return "<ul>" + "".join(items) + "</ul>"


def _icons():
    return (f'<div class="hdr__icons"><button class="hdr__search" type="button" data-open-search aria-label="Search">{ICONS["search"]}<span>search</span></button>'
            f'<a class="hdr__cart" href="{C.SHOP_URL}/cart" data-open-cart aria-label="Cart">{ICONS["bag"]}<span class="badge" data-cart-count></span></a></div>')


def announce():
    return ('<aside class="announce" aria-label="Delivery and returns"><p><span>free delivery in Norway on every order, no minimum</span>'
            '<span class="announce__more"> ⬩ 14 days to return or exchange</span></p></aside>')


def header(active):
    return f'''<a class="skip" href="#main">Skip to content</a>
{announce()}
<header class="hdr" id="top">
<div class="wrap hdr__row">
<button class="hdr__menu" type="button" data-open-menu aria-controls="menu" aria-expanded="false" aria-label="Menu">{ICONS["menu"]}</button>
<a class="hdr__logo" href="/" aria-label="closetoskin home">{logo()}</a>
{_icons()}
</div>
<nav class="wrap hdr__nav" aria-label="Main">{_nav(active)}</nav>
{_mega_underwear()}{_mega_jewellery()}
</header>
<div class="cbar" inert aria-hidden="true"><div class="wrap cbar__row">
<a class="cbar__logo" href="/" aria-label="closetoskin home">{logo()}</a>
<nav class="cbar__nav" aria-label="Main, compact">{_nav(active, compact=True)}</nav>
{_icons()}
</div></div>'''


def phone_menu():
    styles, fibres, _ = _style_counts()
    st = "".join(f'<li><a href="/collections/{s}/">{STYLE_SHORT[s]} <span class="n">{styles.get(s, "")}</span></a></li>' for s in UNDERWEAR_STYLES)
    fb = "".join(f'<li><a href="/collections/{FIBRES[k]["slug"]}/">{FIBRES[k]["label"]} <span class="n">({fibres.get(k, "")})</span></a></li>' for k in FIBRE_ORDER)
    jw = "".join(f'<li><a href="/collections/{s}/">{v[2]}</a></li>' for s, v in JEWELLERY_TYPES.items())

    def exp(i, text, inner):
        return (f'<li class="menu__exp"><button type="button" aria-expanded="false" aria-controls="menu-{i}">{text}{ICONS["plus"]}</button>'
                f'<ul id="menu-{i}" hidden>{inner}</ul></li>')
    return f'''<div class="dlg dlg--left" id="menu" role="dialog" aria-modal="true" aria-label="Menu" hidden>
<div class="dlg__head"><span class="dlg__title">menu</span><button class="icon-btn" type="button" data-dlg-close aria-label="Close menu">{ICONS["close"]}</button></div>
<div class="dlg__body">
<form class="menu__search" role="search" action="/search/" data-search-form><label class="sr-only" for="menu-q">Search</label><input id="menu-q" name="q" type="search" placeholder="search wool, silk, camisole…" autocomplete="off"><button type="submit" aria-label="Search">{ICONS["search"]}</button></form>
<ul class="menu__main">
<li><a href="/collections/all/">shop all</a></li>
{exp("underwear", "underwear", '<li><a href="/collections/underwear/">shop all underwear</a></li>' + st + fb)}
<li><a href="/collections/handbags/">handbags</a></li>
{exp("jewellery", "jewellery", '<li><a href="/collections/accessories/">all jewellery</a></li>' + jw)}
<li><a href="/collections/gifts/">gifts</a></li>
<li><a href="/pages/about-us/">our story</a></li>
</ul>
<ul class="menu__sub">
<li><a href="/pages/wool-silk-guide/#size" data-open-size>find my size</a></li>
<li><a href="/pages/wool-silk-guide/">fit &amp; fibre guide</a></li>
<li><a href="/pages/shipping-returns/">delivery &amp; returns</a></li>
<li><a href="/pages/contact/">contact</a></li>
</ul>
<div class="menu__foot">{copy_email()}<p>{HOURS}</p>{bf("bf bf--mark bf--taupe")}</div>
</div></div>'''


def footer():
    pay = f'<p class="ftr__pay">Payment: {e(C.PAYMENT_NOTE)}</p>' if C.PAYMENT_NOTE else ""
    note = '<p class="ftr__note" data-preview-only>Sign-up opens on the live shop.</p>' if C.PREVIEW else ""
    return f'''<footer class="ftr">
<div class="wrap">
<section class="ftr__news" aria-labelledby="stay-close">
{bf("bf bf--mark bf--onbrown")}
<h2 id="stay-close">stay close</h2>
<p>Now and then, a letter from us: new colours, new pieces and news. Unsubscribe at any time.</p>
<form class="ftr__form" data-live-form action="{C.SHOP_URL}/contact#contact_form" method="post" accept-charset="UTF-8">
<input type="hidden" name="form_type" value="customer"><input type="hidden" name="contact[tags]" value="newsletter">
<label class="sr-only" for="ftr-email">Email address</label>
<input id="ftr-email" type="email" name="contact[email]" placeholder="Your email address" autocomplete="email" required>
<button class="btn btn--stone" type="submit">Subscribe</button>
</form>{note}
<p class="ftr__follow">follow our journey <a href="{C.INSTAGRAM}" rel="noopener">@closetoskin_</a> · <a href="{C.FACEBOOK}" rel="noopener">Facebook</a></p>
</section>
<div class="ftr__cols">
<nav aria-labelledby="f-shop"><h2 class="ftr__h" id="f-shop">shop</h2><ul>
<li><a href="/collections/all/">shop all</a></li><li><a href="/collections/underwear/">underwear</a></li>
<li><a href="/collections/wool-silk-underwear/">by fibre</a></li><li><a href="/collections/handbags/">handbags</a></li>
<li><a href="/collections/accessories/">jewellery</a></li><li><a href="/collections/gifts/">gifts</a></li>
<li><a href="/collections/bestsellers/">bestsellers</a></li></ul></nav>
<nav aria-labelledby="f-help"><h2 class="ftr__h" id="f-help">help</h2><ul>
<li><a href="/pages/wool-silk-guide/#size">find my size</a></li><li><a href="/pages/wool-silk-guide/">fit &amp; fibre guide</a></li>
<li><a href="/pages/shipping-returns/">delivery &amp; returns</a></li><li><a href="/pages/contact/">contact</a></li>
<li><a href="/pages/terms-conditions/">terms &amp; conditions</a></li></ul></nav>
<nav aria-labelledby="f-about"><h2 class="ftr__h" id="f-about">about</h2><ul><li><a href="/pages/about-us/">our story</a></li></ul></nav>
<div class="ftr__contact"><h2 class="ftr__h">contact</h2>{copy_email("copy--onbrown")}<p>{HOURS}</p>
<p>{ADDRESS["street"]}, {ADDRESS["zip"]} {ADDRESS["city"]}, Norway</p></div>
</div>
<div class="ftr__base"><a class="ftr__logo" href="/" aria-label="closetoskin home">{logo(light=True)}</a>
{pay}<p class="ftr__legal">© 2026 Closetoskin · operated by Sommerfugl Consult, org. no. 813 728 362 · prices in NOK incl. 25% VAT</p></div>
</div>
</footer>'''


# --------------------------------------------------------------------------- shared components


def crumbs(items):
    """items: [(name, url or None)], last is the current page. Returns (html, BreadcrumbList LD)."""
    lis = "".join(f'<li><a href="{u}">{e(n)}</a></li>' if u else f'<li aria-current="page">{e(n)}</li>' for n, u in items)
    parent = next(((n, u) for n, u in reversed(items[:-1]) if u), None)
    back = f'<a class="crumbs__back" href="{parent[1]}">{ICONS["back"]}{e(parent[0])}</a>' if parent else ""
    ld = {"@context": "https://schema.org", "@type": "BreadcrumbList", "itemListElement": [
        {"@type": "ListItem", "position": i + 1, "name": n, **({"item": SITE_URL + u} if u else {})} for i, (n, u) in enumerate(items)]}
    return f'<nav class="crumbs wrap" aria-label="Breadcrumb"><ol>{lis}</ol>{back}</nav>', ld


def accordion(title, body, open_=False, id_=""):
    i = f' id="{id_}"' if id_ else ""
    return (f'<details class="acc"{i}{" open" if open_ else ""}><summary>{title}<span class="acc__pm" aria-hidden="true"></span></summary>'
            f'<div class="acc__body"><div>{body}</div></div></details>')


def cart_base(p):
    """The product part of a cart line (CONTRACTS.md): {h, t, u, i, vs}."""
    return {"h": p["handle"], "t": p["display"], "u": p["url"],
            "i": img_url(p["images"][0], 160) if p["images"] else "",
            "vs": [[v["id"], v["colour"], v["size"], v["price"], int(v["available"])] for v in p["variants"]]}


def colour_slug(c):
    return re.sub(r"\W", "", c).lower()


# rendered width of the card image per production crop class (crop-x is 1.39x the frame, crop-y 1.74x)
CARD_SIZES = {"": "(max-width:1023px) 50vw, 400px", "packshot": "(max-width:1023px) 50vw, 280px",
              "crop-x": "(max-width:1023px) 70vw, 560px", "crop-y": "(max-width:1023px) 88vw, 700px"}


def style_counts():
    """{"styles": {slug: n}, "fibres": {key: n}, "jewellery": {slug: n}} (after set_counts)."""
    return _COUNTS


def card(p, eager=False, pos=None, sizes=None):
    """Product card (§2.8): one link wraps image, name, meta, colours. Image #0 only."""
    im = p["images"][0] if p["images"] else None
    tag = '<span class="card__tag">bestseller</span>' if p.get("best") else ""
    n = len(p["colours"])
    dots = "".join(f'<i style="background:{COLOURS.get(c, "#bbb")}"></i>' for c in p["colours"][:4])
    cols = f'<span class="card__cols">{n} colours<span class="card__dots" aria-hidden="true">{dots}</span></span>' if n > 1 else ""
    fc = frame_cls(p, 0)
    sizes = sizes or CARD_SIZES.get(fc, CARD_SIZES[""])
    data = {"data-h": p["handle"], "data-w": p["fibre"] or "", "data-y": p["group"] or "", "data-cat": p["cat"],
            "data-c": " ".join(colour_slug(c) for c in p["colours"]),
            "data-hex": " ".join(COLOURS.get(c, "#bbb") for c in p["colours"]), "data-p": f'{p["price"]:.0f}', "data-wool": p["wool"],
            "data-i": p["i"] if pos is None else pos, "data-item": json.dumps(cart_base(p), separators=(",", ":"))}
    attrs = " ".join(f'{k}="{e(v)}"' for k, v in data.items())
    return (f'<article class="card" {attrs}><a class="card__link" href="{p["url"]}">'
            f'<span class="card__media{" " + fc if fc else ""}">{picture(im, alt_text(p), sizes, (360, 540, 720, 900), eager)}{tag}</span>'
            f'<span class="card__name">{e(p["display"])}</span><span class="card__meta">{e(card_meta(p))}</span>'
            f'<span class="card__price">{money(p["price"])}</span>{cols}</a></article>')


def grid(cards_html, cls=""):
    return f'<div class="grid{" " + cls if cls else ""}">{cards_html}</div>'


# --------------------------------------------------------------------------- page

ORG_LD = {
    "@context": "https://schema.org", "@type": "OnlineStore", "@id": SITE_URL + "/#org", "name": BRAND, "url": SITE_URL + "/",
    "logo": SITE_URL + "/assets/img/logo-720.webp", "email": EMAIL, "foundingDate": "2009",
    "address": {"@type": "PostalAddress", "streetAddress": ADDRESS["street"], "postalCode": ADDRESS["zip"],
                "addressLocality": ADDRESS["city"], "addressCountry": ADDRESS["country"]},
    "sameAs": C.SOCIAL,
    "hasMerchantReturnPolicy": {"@type": "MerchantReturnPolicy", "applicableCountry": "NO",
                                "returnPolicyCategory": "https://schema.org/MerchantReturnFiniteReturnWindow",
                                "merchantReturnDays": 14, "returnMethod": "https://schema.org/ReturnByMail",
                                "returnFees": "https://schema.org/ReturnFeesCustomerResponsibility"},
}
SHIP_LD = {"@type": "OfferShippingDetails", "shippingRate": {"@type": "MonetaryAmount", "value": 0, "currency": "NOK"},
           "shippingDestination": {"@type": "DefinedRegion", "addressCountry": "NO"},
           "deliveryTime": {"@type": "ShippingDeliveryTime",
                            "handlingTime": {"@type": "QuantitativeValue", "minValue": 0, "maxValue": 1, "unitCode": "DAY"},
                            "transitTime": {"@type": "QuantitativeValue", "minValue": 2, "maxValue": 5, "unitCode": "DAY"}}}

ASSET_V = {}   # filled by assets.build_assets(): {"css": hash, "js": hash}


def page(path, title, desc, body, active="", ld=(), og_image=None, preload=None, size=False, index=True, cls=""):
    """Write one page. size=True includes the find-my-size sheet (underwear pages only, never bags/jewellery).
    index=False keeps it out of the sitemap and adds noindex (search, checkout)."""
    from . import cart, search, size as size_mod   # page modules own these overlays
    canon = SITE_URL + path
    robots = "noindex" if (C.NOINDEX or not index) else "index,follow,max-image-preview:large"
    og = f'<meta property="og:image" content="{e(og_image)}">' if og_image else ""
    # preload: (href, srcset, sizes[, media]) or a list of them (art-directed heroes preload per breakpoint)
    pres = preload if isinstance(preload, list) else [preload] if preload else []
    pre = "".join(f'<link rel="preload" as="image" href="{e(x[0])}" imagesrcset="{e(x[1])}" imagesizes="{e(x[2])}"'
                  + (f' media="{e(x[3])}"' if len(x) > 3 else "") + ' fetchpriority="high">' for x in pres)
    lds = "".join(f'<script type="application/ld+json">{json.dumps(x, ensure_ascii=False, separators=(",", ":"))}</script>' for x in ld)
    cfg = json.dumps(C.JS_CFG, separators=(",", ":"))
    doc = f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>{e(title)}</title>
<meta name="description" content="{e(desc)}">
<link rel="canonical" href="{canon}">
<meta name="robots" content="{robots}">
<meta property="og:site_name" content="{BRAND}"><meta property="og:type" content="{'product' if path.startswith('/products/') else 'website'}"><meta property="og:title" content="{e(title)}"><meta property="og:description" content="{e(desc)}"><meta property="og:url" content="{canon}">{og}
<meta name="twitter:card" content="summary_large_image">
<meta name="theme-color" content="#f0efeb">
<link rel="icon" href="/favicon.svg" type="image/svg+xml">
<link rel="apple-touch-icon" href="/apple-touch-icon.png">
<link rel="preconnect" href="{CDN}">
<link rel="preload" href="/assets/fonts/jost-var.woff2" as="font" type="font/woff2" crossorigin>
<link rel="preload" href="/assets/fonts/mulish-var.woff2" as="font" type="font/woff2" crossorigin>
{pre}
<link rel="stylesheet" href="/assets/styles.css?v={ASSET_V.get('css', '0')}">
<script>document.documentElement.classList.add("js");window.CTS_CFG={cfg};</script>
<script src="/assets/app.js?v={ASSET_V.get('js', '0')}" defer></script>
{lds}
</head>
<body{f' class="{cls}"' if cls else ""}>
{SYMBOLS}
{header(active)}
<main id="main">
{body}
</main>
{footer()}
{phone_menu()}
{cart.drawer()}
{search.overlay()}
{size_mod.sheet() if size else ""}
<div class="scrim" hidden></div>
<p class="sr-only" id="live" aria-live="polite"></p>
</body>
</html>'''
    out = C.DIST / path.lstrip("/") / "index.html" if path.endswith("/") else C.DIST / path.lstrip("/")
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(re.sub(r"\n\s*\n", "\n", doc))
    if index and not C.NOINDEX and path != "/404.html":
        SITEMAP.append(path)
