"""Every /collections/… page: underwear, the 7 styles, 5 fibre pages, 15 line pages, handbags, jewellery and its
4 types, bestsellers, all, gifts. Spec §3.2, §3.4, F7, F8, F16, F19. Owner: WP2 collections
(this file, src/css/40-collection.css, 45-quickadd.css, src/js/40-collection.js, 45-quickadd.js).

Filter state lives in a plain hash (CONTRACTS): #f8515-y<style>-cblack-sasc-all; gifts use #u500|mid|o1500 and
underwear|jewellery|handbags. Every count on the page is computed here from the catalogue; JS recomputes them live.
"""
import html

from . import config as C
from . import data as D
from .imagery import art
from .shell import page, card, crumbs, money, colour_slug, bf, e, img_url, ICONS

CAP = 24                     # grid cells shown before "Show all N" (the editorial card takes one of them)
STYLES = list(D.UNDERWEAR_STYLES)
SORTS = [("", "Featured"), ("asc", "Price, low to high"), ("desc", "Price, high to low"), ("wool", "Most wool first")]
# her six, in the home order (§3.1)
BEST_ORDER = ["Ilary round-neck top", "Fiordaliso tank top", "Arianna camisole", "909 silk long-sleeve top", "Emily camisole",
              "Sara tank bodysuit"]
# jewellery: the three home pieces first; mannequin-label and off-palette shots (§5) last in their tier
JEW_FIRST = ["1S051", "1S403B", "1S055B"]
JEW_LAST = {"1S125N", "1S125B", "1V129", "1v106", "V100/42H"}
SIZES = "sizes S, M, L"
FREE = "free delivery in Norway"
SIZES_CARD = "(max-width:1023px) 50vw, 380px"


def pieces(n):
    return f"{n} piece" if n == 1 else f"{n} pieces"


# --------------------------------------------------------------------------- ordering


def featured_underwear(items, best):
    rank = {p["handle"]: k for k, p in enumerate(best)}
    return sorted(items, key=lambda p: (rank.get(p["handle"], 99), p["group"] == "leggings-briefs", p["line"][0].isdigit(),
                                        p["line"], STYLES.index(p["group"]), p["i"]))


def featured_jewellery(items):
    tier = {"A": 0, "B": 1, "C": 2}
    first = {c: k for k, c in enumerate(JEW_FIRST)}
    return sorted(items, key=lambda p: (tier[p["tier"]], first.get(p["code"], 9), p["code"] in JEW_LAST, p["i"]))


def colours_of(items):
    seen = []
    for p in items:
        for c in p["colours"]:
            if c not in seen:
                seen.append(c)
    order = list(D.COLOURS)
    return sorted(seen, key=lambda c: order.index(c) if c in order else 99)


# --------------------------------------------------------------------------- controls


def chip(k, v, label, n, swatch=None, count=True):
    sw = f'<i style="background:{swatch}" aria-hidden="true"></i>' if swatch else ""
    dis = ' aria-disabled="true"' if count and n == 0 else ""
    num = f' (<span class="n">{n}</span>)' if count else ""
    pressed = "false" if v else "true"      # the "all" option of a segmented control starts pressed
    return (f'<button class="chip" type="button" data-k="{k}" data-v="{e(v)}" aria-pressed="{pressed}"{dis}>'
            f'{sw}<span>{e(label)}{num}</span></button>')


def facets(items, kind):
    """[(key, legend, [(value, label, count, swatch)])] for the toolbar and the phone sheet."""
    groups = []
    if len(items) <= 6:
        return groups
    fib = [k for k in D.FIBRE_ORDER if any(p["fibre"] == k for p in items)]
    if len(fib) > 1:
        groups.append(("w", "fibre", [(k, D.FIBRES[k]["label"], sum(p["fibre"] == k for p in items), None) for k in fib]))
    if kind in ("fibre", "line"):
        ys = [s for s in STYLES if any(p["group"] == s for p in items)]
        if len(ys) > 1:
            groups.append(("y", "style", [(s, D.STYLE_SHORT[s], sum(p["group"] == s for p in items), None) for s in ys]))
    cols = colours_of(items)
    if len(cols) > 1:
        groups.append(("c", "colour", [(colour_slug(c), c, sum(c in p["colours"] for p in items), D.COLOURS.get(c, "#bbb"))
                                       for c in cols]))
    return groups


def sorts_for(items):
    wools = {p["wool"] for p in items}
    return [s for s in SORTS if s[0] != "wool" or len(wools) > 1]


def toolbar(items, groups, sorts):
    """Sticky toolbar (desktop: fibre chips, colour/style popovers, sort select, live count; phone: "Filter & sort (n)")
    plus the phone bottom sheet with the same groups and a live "Show N pieces" footer."""
    n = len(items)
    chips = lambda vals, k: "".join(chip(k, v, lbl, c, sw) for v, lbl, c, sw in vals)
    inline, pops = "", ""
    for k, legend, vals in groups:
        if k == "w":
            inline = f'<div class="col-bar__f" role="group" aria-label="Fibre">{chips(vals, k)}</div>'
        else:
            pops += (f'<details class="col-pop"><summary class="chip">{legend}{ICONS["chevron"]}</summary><div class="col-pop__p">'
                     f'<div class="chips" role="group" aria-label="{legend.capitalize()}">{chips(vals, k)}</div></div></details>')
    opts = "".join(f'<option value="{v}">{lbl}</option>' for v, lbl in sorts)
    has_sort = len(sorts) > 1 and n > 1
    sort = f'<label class="sr-only" for="sort">Sort by</label><select class="input col-sort" id="sort">{opts}</select>' if has_sort else ""
    label = "Filter &amp; sort" if groups else "Sort"
    opener = (f'<button class="chip col-bar__open" type="button" aria-haspopup="dialog" aria-controls="col-sheet"><span>{label} <span data-nf></span></span></button>'
              if has_sort else "")
    bar = (f'<div class="col-bar" id="col-bar"><div class="wrap">{opener}{inline}{pops}'
           f'<p class="col-count small" id="count" data-cn aria-live="polite" aria-atomic="true">{pieces(n)}</p>{sort}</div></div>'
           f'<div class="wrap col-act" id="col-act">{removers(groups, "chip")}'
           f'<button class="btn-text" type="button" data-clear>Clear all</button></div>')
    if not has_sort:
        return bar, ""
    body = "".join(f'<fieldset class="col-g"><legend>{legend}</legend><div class="chips">{chips(vals, k)}</div></fieldset>'
                   for k, legend, vals in groups)
    body += f'<div class="col-g"><label for="sort-m">sort</label><select class="input col-sort" id="sort-m">{opts}</select></div>'
    title = "filter &amp; sort" if groups else "sort"
    clear = '<button class="btn-text" type="button" data-clear>Clear all</button>' if groups else ""
    sheet = f'''<div class="dlg dlg--sheet col-sheet" id="col-sheet" role="dialog" aria-modal="true" aria-labelledby="col-sheet-h" hidden>
<div class="dlg__head"><h2 id="col-sheet-h">{title}</h2><button class="icon-btn" type="button" data-dlg-close aria-label="Close {title}">{ICONS["close"]}</button></div>
<div class="dlg__body">{body}</div>
<div class="dlg__foot" aria-live="polite"><button class="btn" type="button" data-dlg-close><span>Show <span data-cn>{pieces(n)}</span></span></button>{clear}</div>
</div>'''
    return bar, sheet


# --------------------------------------------------------------------------- blocks


def ed_card(kind):
    """The editorial card, 7th grid item, hidden while filtering (§3.2 layout 4)."""
    if kind == "warmth":
        short = {"8515": "85/15 wool &amp; silk", "7030": "70/30 wool &amp; silk", "cws": "cotton blend", "silk": "pure silk"}
        rows = "".join(f'<li><a href="/collections/{D.FIBRES[k]["slug"]}/">{short[k]}</a></li>' for k in D.FIBRE_ORDER)
        return (f'<article class="col-ed" data-ed><h2>warmth follows wool content</h2>'
                f'<p class="small">From the most wool to pure silk:</p><ol>{rows}</ol></article>')
    if kind == "weave":
        return (f'<article class="col-ed col-ed--img" data-ed><div class="col-ed__m" style="aspect-ratio:1">'
                f'{art("story-weave", "Hand-woven leather, close up", SIZES_CARD)}</div>'
                f'<p>Woven by hand in Italy using the tubular method, so there are no side seams.</p></article>')
    if kind == "jewel":
        return (f'<article class="col-ed col-ed--img" data-ed><div class="col-ed__m">'
                f'{art("jewel-lead", "Jewellery by Maria Calderara, worn", SIZES_CARD)}</div>'
                f'<p>Many of our pieces are handmade in Venice by Maria Calderara.</p></article>')
    return ""


def compare(under, current=None):
    """'compare our four fibres': composition · warmth, by wool content · pieces · from · lines · link (F7)."""
    rows = ""
    for k in D.FIBRE_ORDER:
        F = D.FIBRES[k]
        its = [p for p in under if p["fibre"] == k]
        lines = ", ".join(sorted({p["line"] for p in its}, key=lambda l: (l[0].isdigit(), l)))
        link = ('<span class="small">this page</span>' if k == current else
                f'<a href="/collections/{F["slug"]}/">shop all<span class="sr-only"> {F["label"]}</span></a>')
        rows += (f'<tr{" aria-current=true" if k == current else ""}><th scope="row">{F["label"]}</th>'
                 f'<td>{F["warmth"]}</td>'
                 f'<td class="num">{len(its)}</td><td class="num">{money(min(p["price"] for p in its))}</td><td>{lines}</td><td>{link}</td></tr>')
    return f'''<section class="sec col-cmp" aria-labelledby="cmp-h"><div class="wrap">
<h2 id="cmp-h">compare our four fibres</h2>
<div class="tbl-wrap"><table class="tbl"><thead><tr><th scope="col">composition</th><th scope="col">warmth, by wool content</th><th scope="col">pieces</th><th scope="col">from</th><th scope="col">lines</th><th scope="col"><span class="sr-only">link</span></th></tr></thead>
<tbody>{rows}</tbody></table></div></div></section>'''


def row(links, label):
    """Style / type / category row of text links with counts; the current one is underlined."""
    lis = "".join(f'<li><a href="{u}"{" aria-current=page" if cur else ""}>{e(t)} <span class="n">{n}</span></a></li>' for t, u, n, cur in links)
    return f'<nav class="col-row" aria-label="{label}"><ul>{lis}</ul></nav>'


def style_row(under, path):
    links = [("all underwear", "/collections/underwear/", len(under), path == "/collections/underwear/")]
    links += [(D.STYLE_SHORT[s], f"/collections/{s}/", sum(p["group"] == s for p in under), path == f"/collections/{s}/") for s in STYLES]
    return row(links, "Styles")


def type_row(jew, path):
    links = [("all jewellery", "/collections/accessories/", len(jew), path == "/collections/accessories/")]
    links += [(v[2], f"/collections/{s}/", sum(p["group"] == s for p in jew), path == f"/collections/{s}/") for s, v in D.JEWELLERY_TYPES.items()]
    return row(links, "Jewellery types")


def removers(groups, cls):
    """One button per filter value; JS shows only those whose value is active. Chips read "Pomegranate ×"; in the
    empty state they read 'Remove "Pomegranate" (3)' with the count that would come back (§3.2 layout 5)."""
    out = ""
    for k, legend, vals in groups:
        for v, lbl, n, sw in vals:
            if not v:
                continue
            text = (f'<span class="sr-only">Remove </span>{e(lbl)} <span aria-hidden="true">×</span>' if cls == "chip"
                    else f'<span>Remove "{e(lbl)}" (<span class="r"></span>)</span>')
            out += f'<button class="{cls} col-x" type="button" data-k="{k}" data-v="{e(v)}" data-x hidden>{text}</button>'
    return out


def empty(groups):
    return (f'<div class="col-empty wm center" id="col-empty" hidden>{bf("bf bf--wm")}<h2>nothing in that combination</h2>'
            f'<div class="col-empty__a">{removers(groups, "btn")}<button class="btn btn--outline" type="button" data-clear>Clear all</button></div>'
            f'<p><a class="btn-text" href="/#feels-right">which one feels right?</a></p></div>')


TOP = f'<button class="icon-btn col-top" type="button" hidden aria-label="Back to top">{ICONS["chevron"]}</button>'


def grid_html(cards, n, groups, ed=""):
    """cards: list of card HTML in featured order. Cells after the cap get .is-more (shown without JS)."""
    cap = CAP - 1 if ed else CAP
    cells = [c.replace('<article class="card"', '<article class="card is-more"', 1) if k >= cap else c for k, c in enumerate(cards)]
    if ed:
        cells.insert(min(6, len(cells)), ed)
    more = f'<div class="col-more center" hidden><button class="btn btn--outline" type="button" id="col-all">Show all {n}</button></div>' if n > cap else ""
    return f'<h2 class="sr-only">pieces</h2><div class="grid col-grid" id="col-grid">{"".join(cells)}</div>{more}{empty(groups)}'


def cards_for(items, extra=None):
    """Cards in featured order. Cards with more than 4 colours (card dots stop at 4) carry data-hex for quick add."""
    out = []
    for k, p in enumerate(items):
        h = card(p, eager="high" if k == 0 else k < 3, pos=k)
        attrs = extra(p) if extra else ""
        if len(p["colours"]) > 4:
            attrs += f' data-hex="{" ".join(D.COLOURS.get(c, "") for c in p["colours"])}"'
        if attrs:
            h = h.replace('<article class="card" ', f'<article class="card" {attrs.strip()} ', 1)
        out.append(h)
    return out


def preload(items):
    im = items[0]["images"][0] if items and items[0]["images"] else None
    if not im:
        return None
    ws = [w for w in (360, 540, 720) if w <= im["w"]] or [min(360, im["w"])]
    return img_url(im, ws[min(1, len(ws) - 1)]), ", ".join(f"{img_url(im, w)} {w}w" for w in ws), SIZES_CARD


def ld_for(path, name, desc, items, bld):
    name = html.unescape(name)   # h1 source may carry entities ("wool &amp; silk"); JSON wants the text
    return [bld, {"@context": "https://schema.org", "@type": "CollectionPage", "name": name, "description": desc, "url": C.SITE_URL + path,
                  "mainEntity": {"@type": "ItemList", "numberOfItems": len(items), "itemListElement": [
                      {"@type": "ListItem", "position": i + 1, "url": C.SITE_URL + p["url"], "name": p["name"]} for i, p in enumerate(items)]}}]


def collection(path, title, desc, h1, intro, facts, items, trail, kind, active="", head_extra="", ed="", after="", size=False):
    nav, bld = crumbs(trail)
    groups = facets(items, kind)
    bar, sheet = toolbar(items, groups, sorts_for(items))
    intro_html = f'<p class="col-intro">{intro}</p>' if intro else ""
    body = f'''{nav}
<header class="wrap col-head center"><h1 tabindex="-1">{h1}</h1>{intro_html}<p class="small col-facts">{facts}</p>{head_extra}</header>
{bar}
<div class="wrap col-body">{grid_html(cards_for(items), len(items), groups, ed)}</div>
{after}{sheet}{TOP}'''
    og = img_url(items[0]["images"][0], min(1200, items[0]["images"][0]["w"])) if items and items[0]["images"] else None
    page(path, title, desc, body, active, ld_for(path, h1, desc, items, bld), og, preload(items), size=size)


def closing(key):
    copy = D.COLLECTION_COPY.get(key)
    return f'<section class="sec col-copy"><div class="wrap narrow prose long">{copy}</div></section>' if copy else ""


# --------------------------------------------------------------------------- pages


def build(products, best):
    best = sorted(best, key=lambda p: BEST_ORDER.index(p["display"]) if p["display"] in BEST_ORDER else 9)
    under = featured_underwear([p for p in products if p["cat"] == "underwear"], best)
    bags = [p for p in products if p["cat"] == "handbags"]
    jew = featured_jewellery([p for p in products if p["cat"] == "accessories"])
    home, uw = ("home", "/"), ("underwear", "/collections/underwear/")
    UW = "/collections/underwear/"
    ship = D.SHIP_META

    # underwear (56)
    collection(UW, "Wool & Silk and Pure Silk Underwear | Closetoskin",
               f"Fine-knit underwear in wool, silk and cotton, made to be worn close to the skin: {len(under)} pieces in sizes S, M, L. {ship}.",
               "underwear", "Fine-knit underwear in wool, silk and cotton, made to be worn close to the skin.",
               f"{pieces(len(under))} · {SIZES} · {FREE}", under, [home, ("underwear", None)], "underwear", UW,
               style_row(under, UW), ed_card("warmth"), compare(under), size=True)

    # the 7 styles
    for s, (sing, title, h1, intro) in D.UNDERWEAR_STYLES.items():
        items = [p for p in under if p["group"] == s]
        path = f"/collections/{s}/"
        fib = {p["fibre"] for p in items}
        note = (f'<p class="small col-note">Our {h1} come only in {D.FIBRES[fib.pop()]["label"]}.</p>' if len(fib) == 1 else "")
        collection(path, f"{title} | Wool & Silk Underwear | Closetoskin",
                   f"{intro} {pieces(len(items))} in sizes S, M, L. {ship}.", h1, intro,
                   f"{pieces(len(items))} · {SIZES} · {FREE}", items, [home, uw, (D.STYLE_SHORT[s], None)], "style", UW,
                   note + style_row(under, path), ed_card("warmth"), closing(s), size=True)

    # fibre pages (33 / 10 / 4 / 9) and wool & silk (43)
    for k in D.FIBRE_ORDER:
        F = D.FIBRES[k]
        items = [p for p in under if p["fibre"] == k]
        path = f"/collections/{F['slug']}/"
        lo = money(min(p["price"] for p in items))
        collection(path, f"{F['title']} | Closetoskin",
                   f"{F['sentence']} {pieces(len(items))} from {lo}, in sizes S, M, L. {ship}.",
                   F["label"], F["sentence"], f"{pieces(len(items))} · from {lo} · {SIZES}", items,
                   [home, uw, (F["label"], None)], "fibre", UW, "", "", compare(under, k) + closing(F["slug"]), size=True)
    ws = [p for p in under if p["fibre"] in ("8515", "7030")]
    collection("/collections/wool-silk-underwear/", "Wool & Silk Underwear | Closetoskin",
               f"Wool for warmth, silk for softness against the skin, in two blends: 85% wool · 15% silk and 70% wool · 30% silk. "
               f"{pieces(len(ws))} in sizes S, M, L. {ship}.",
               "wool &amp; silk", "Wool for warmth, silk for softness against the skin, in two blends: 85% wool · 15% silk and 70% wool · 30% silk.",
               f"{pieces(len(ws))} · from {money(min(p['price'] for p in ws))} · {SIZES}", ws, [home, uw, ("wool & silk", None)], "fibre", UW,
               "", "", compare(under) + closing("wool-silk-underwear"), size=True)

    # 15 line pages
    for line, its in D.lines(products).items():
        items = [p for p in under if p["line"] == line]
        items.sort(key=lambda p: (STYLES.index(p["group"]), p["i"]))
        fib = {p["fibre"] for p in items}
        comp = " and ".join(D.FIBRES[f]["label"] for f in D.FIBRE_ORDER if f in fib)
        cols = ", ".join(c.lower() for c in colours_of(items))
        garments = []
        for p in items:
            g = D.SHORT_STYLE[p["style"]]
            if g not in garments:
                garments.append(g)
        glist = ", ".join(garments[:-1]) + (" and " if len(garments) > 1 else "") + garments[-1]
        path = f"/collections/{D.line_slug(line)}/"
        intro = D.FIBRES[next(iter(fib))]["sentence"] if len(fib) == 1 else ""
        collection(path, f"The {line} Line | Closetoskin",
                   f"The {line} line in {comp}: {glist}. Sizes S, M, L. {ship}.",
                   f"the {line} line", intro, f"{pieces(len(items))} in {comp} · {cols} · {SIZES}", items,
                   [home, uw, (f"the {line} line", None)], "line", UW, size=True)

    # handbags (5)
    collection("/collections/handbags/", "Hand-Woven Italian Leather Handbags | Closetoskin", D.HANDBAGS_META, "handbags",
               "Woven by hand in Italy using the tubular method, so there are no side seams.", f"{pieces(len(bags))} · {FREE}",
               bags, [home, ("handbags", None)], "bags", "/collections/handbags/", "", ed_card("weave"), closing("handbags"))

    # jewellery (46) and its 4 types
    J = "/collections/accessories/"
    collection(J, "Jewellery by Maria Calderara | Closetoskin",
               f"Necklaces, bracelets, earrings and rings by the Italian designer Maria Calderara, many of them handmade in Venice. {ship}.",
               "jewellery", "Necklaces, bracelets, earrings and rings by the Italian designer Maria Calderara, many of them handmade in Venice.",
               f"{pieces(len(jew))} · {FREE}", jew, [home, ("jewellery", None)], "jewellery", J, type_row(jew, J), ed_card("jewel"),
               closing("accessories"))
    for s, (sing, title, h1, intro) in D.JEWELLERY_TYPES.items():
        items = [p for p in jew if p["group"] == s]
        path = f"/collections/{s}/"
        collection(path, f"{title} | Closetoskin", f"{intro} {ship}.", h1, intro, f"{pieces(len(items))} · {FREE}", items,
                   [home, ("jewellery", J), (h1, None)], "jewellery", J, type_row(jew, path), ed_card("jewel"), closing("accessories"))

    # bestsellers (6) and all (107)
    collection("/collections/bestsellers/", "Bestsellers | Closetoskin",
               f"Our bestsellers in wool & silk, pure silk and cotton, wool & silk: a good place to start. Sizes S, M, L. {ship}.",
               "bestsellers", "Our bestsellers: a good place to start.", f"{pieces(len(best))} · {SIZES} · {FREE}", best,
               [home, ("bestsellers", None)], "best", "", size=True)
    allp = under + bags + jew
    cats = row([("underwear", UW, len(under), False), ("handbags", "/collections/handbags/", len(bags), False),
                ("jewellery", J, len(jew), False)], "Categories")
    collection("/collections/all/", "Shop All – Underwear, Handbags & Jewellery | Closetoskin",
               f"Every Closetoskin piece: underwear in wool, silk and cotton, hand-woven Italian leather bags and jewellery by Maria Calderara. {ship}.",
               "shop all", "Every piece in one place: underwear, handbags and jewellery.", f"{pieces(len(allp))} · {FREE}", allp,
               [home, ("shop all", None)], "all", "/collections/all/", cats)

    build_gifts(under, bags, jew)


def build_gifts(under, bags, jew):
    """§3.4: budget × type segmented controls with hash state (#u500|mid|o1500, underwear|jewellery|handbags)."""
    budget = lambda p: "u500" if p["price"] < 500 else "mid" if p["price"] <= 1500 else "o1500"
    kind = lambda p: {"underwear": "underwear", "handbags": "handbags"}.get(p["cat"], "jewellery")
    # within underwear, leggings and briefs sort last
    items = sorted(under, key=lambda p: p["group"] == "leggings-briefs") + jew + bags
    B = [("u500", "under NOK 500"), ("mid", "NOK 500–1,500"), ("o1500", "over NOK 1,500")]
    T = [("underwear", "underwear"), ("jewellery", "jewellery"), ("handbags", "handbags")]

    def seg(k, legend, opts, fn):
        btns = chip(k, "", "all", 0, count=False) + "".join(chip(k, v, lbl, sum(fn(p) == v for p in items)) for v, lbl in opts)
        return f'<div class="col-seg"><p class="small" id="seg-{k}">{legend}</p><div role="group" aria-labelledby="seg-{k}">{btns}</div></div>'

    groups = [("b", "budget", [(v, l, 0, None) for v, l in B]), ("t", "type", [(v, l, 0, None) for v, l in T])]
    nav, bld = crumbs([("home", "/"), ("gifts", None)])
    last = f'<p class="small">Order by {e(C.XMAS_LAST_ORDER)} for Christmas</p>' if C.XMAS_LAST_ORDER else ""
    cards = cards_for(items, lambda p: f'data-b="{budget(p)}" data-t="{kind(p)}"')
    body = f'''{nav}
<header class="wrap col-head center"><h1 tabindex="-1">the perfect, unforgettable gift</h1><p class="col-intro">Free delivery in Norway on every order.</p>
<div class="col-gift" id="col-bar">{seg("b", "budget", B, budget)}{seg("t", "type", T, kind)}
<p class="small" id="count" data-cn aria-live="polite" aria-atomic="true">{pieces(len(items))}</p></div></header>
<div class="wrap col-body">{grid_html(cards, len(items), groups)}
<div class="col-eta center"><p class="small">Free delivery in Norway · estimated <span data-eta>2–5 days with Posten</span></p>{last}</div></div>
{TOP}'''
    lo = lambda its: money(min(p["price"] for p in its))
    desc = (f"Gifts from Closetoskin: fine-knit underwear from {lo(under)}, jewellery by Maria Calderara from {lo(jew)} and "
            f"hand-woven Italian leather bags from {lo(bags)}. Free delivery in Norway.")
    og = img_url(bags[0]["images"][0], min(1200, bags[0]["images"][0]["w"])) if bags and bags[0]["images"] else None
    page("/collections/gifts/", "Gifts in Silk, Wool & Leather | Closetoskin", desc, body, "/collections/gifts/",
         ld_for("/collections/gifts/", "the perfect, unforgettable gift", desc, items, bld), og, preload(items))
