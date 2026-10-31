"""Catalogue loading, naming and every fact the site states.

Everything here is shared by all page modules. Facts come from the live store only (see AUDIT.md);
nothing is invented: no stock, reviews, fit claims or discounts.
"""
import html
import json
import re

from .config import ROOT, EMAIL

# --------------------------------------------------------------------------- styles, fibres, types

# slug: (singular, page title for <title>, lowercase h1, intro)
UNDERWEAR_STYLES = {
    "camisoles": ("Camisole", "Camisoles", "camisoles",
                  "Thin straps and a fine knit, to wear close to the skin under a shirt, a jumper or a dress."),
    "tank-tops": ("Tank Top", "Tank Tops & Sleeveless Tops", "tank tops & sleeveless tops",
                  "Wider straps for a little more coverage on the shoulders."),
    "short-sleeve-tops": ("Short-Sleeve Top", "Short-Sleeve Tops", "short-sleeve tops",
                          "Short sleeves for a little more cover under knitwear and jackets."),
    "long-sleeve-tops": ("Long-Sleeve Top", "Long-Sleeve Tops & Turtlenecks", "long-sleeve tops & turtlenecks",
                         "Long sleeves in a fine knit, close to the body, for colder days. Round necks, mock necks and turtlenecks."),
    "bodysuits": ("Bodysuit", "Bodysuits", "bodysuits",
                  "A bodysuit that stays tucked in, for a smooth line under trousers and skirts."),
    "cardigans-boleros": ("Cardigan", "Cardigans, Boleros & Gilets", "cardigans, boleros & gilets",
                          "Soft knits to wear over your camisoles and tops."),
    "leggings-briefs": ("Leggings", "Leggings, Shorts & Briefs", "leggings, shorts & briefs",
                        "Leggings, shorts and culotte briefs, to wear with the tops of the same line."),
}
# short lowercase labels used in nav, chips and tiles
STYLE_SHORT = {"camisoles": "camisoles", "tank-tops": "tank tops", "short-sleeve-tops": "short sleeves",
               "long-sleeve-tops": "long sleeves", "bodysuits": "bodysuits", "cardigans-boleros": "cardigans & boleros",
               "leggings-briefs": "leggings & briefs"}

JEWELLERY_TYPES = {
    # slug: (singular, page title, lowercase h1, intro)
    "necklaces": ("Necklace", "Necklaces by Maria Calderara", "necklaces",
                  "Necklaces by the Italian designer Maria Calderara, many of them handmade in Venice."),
    "bracelets": ("Bracelet", "Bracelets by Maria Calderara", "bracelets",
                  "Bracelets by the Italian designer Maria Calderara, many of them handmade in Venice."),
    "earrings": ("Earrings", "Earrings by Maria Calderara", "earrings",
                 "Earrings by the Italian designer Maria Calderara, many of them handmade in Venice."),
    "rings": ("Ring", "Rings by Maria Calderara", "rings",
              "Rings by the Italian designer Maria Calderara, many of them handmade in Venice."),
}

# The four real fibres, in wool order (F7). `scale` is the 4-step warmth scale, by wool content.
FIBRES = {
    "8515": {"slug": "wool-silk-85-15", "label": "85% wool · 15% silk", "numeral": "85 / 15", "name": "wool & silk",
             "title": "85% Wool & 15% Silk Underwear", "wool": 85, "scale": 4, "warmth": "warmest",
             "sentence": "Mostly wool for warmth, with silk to make it soft against the skin.",
             "reason": "85% wool · 15% silk — the most wool we make"},
    "7030": {"slug": "wool-silk-70-30", "label": "70% wool · 30% silk", "numeral": "70 / 30", "name": "wool & silk",
             "title": "70% Wool & 30% Silk Underwear", "wool": 70, "scale": 3, "warmth": "warm",
             "sentence": "Still mostly wool, with twice the silk of our 85/15.",
             "reason": "70% wool · 30% silk — still mostly wool, with more silk"},
    "cws": {"slug": "cotton-wool-silk", "label": "cotton, wool & silk", "numeral": "48 / 44 / 8", "name": "cotton, wool & silk",
            "title": "Cotton, Wool & Silk Underwear", "wool": 44, "scale": 2, "warmth": "medium",
            "sentence": "Cotton for softness, wool for warmth, a touch of silk against the skin.",
            "reason": "48% cotton · 44% wool · 8% silk — cotton for softness"},
    "silk": {"slug": "silk-underwear", "label": "pure silk", "numeral": "100", "name": "pure silk",
             "title": "Pure Silk Underwear", "wool": 0, "scale": 1, "warmth": "light",
             "sentence": "Pure silk, light and smooth: the closest thing to that feeling we started with.",
             "reason": "100% silk — no wool, light and smooth"},
}
FIBRE_ORDER = ["8515", "7030", "cws", "silk"]
WARMTH = ["light", "medium", "warm", "warmest"]   # always shown labelled "by wool content"

# Garment sentence for underwear descriptions (§3.3). No "warmest" anywhere.
GARMENT_COPY = {
    "Camisole": "A fine-knit camisole with thin straps, to wear close to the skin under a shirt, a jumper or a dress.",
    "Tank Top": "Wider straps for a little more coverage on the shoulders, under a blouse or a jumper.",
    "Sleeveless Top": "A sleeveless cut that sits neatly under blouses, dresses and jumpers.",
    "Sleeveless Turtleneck": "A sleeveless turtleneck that keeps the neck covered under jackets and cardigans.",
    "Short-Sleeve Top": "Short sleeves for a little more cover under knitwear and jackets.",
    "Long-Sleeve Top": "Long sleeves in a fine knit, close to the body, for colder days.",
    "Long-Sleeve Turtleneck": "A fine-knit turtleneck with long sleeves, close to the body.",
    "Long-Sleeve Mock-Neck Top": "A softly raised mock neck and long sleeves in a fine knit.",
    "Long-Sleeve Round-Neck Top": "A clean round neck and long sleeves, to wear under a jumper or on its own.",
    "Long-Sleeve Bodysuit": "A long-sleeve bodysuit that stays tucked in, for a smooth line under trousers and skirts.",
    "Tank Bodysuit": "A sleeveless bodysuit that stays tucked in, for a smooth line under trousers and skirts.",
    "Cardigan": "A soft knit cardigan to wear over your camisoles and tops.",
    "Bolero": "A cropped bolero for the shoulders and arms, over a camisole or a dress.",
    "Gilet": "A sleeveless gilet to wear over your tops and camisoles.",
    "Leggings": "Close-fitting leggings, under trousers or on their own at home.",
    "Shorts": "Soft shorts to wear with the tops of the same line.",
    "Culotte Briefs": "Culotte briefs to wear with the tops of the same line.",
}
# garment noun used in display names: "Emily camisole", "Ilary turtleneck"
SHORT_STYLE = {
    "Camisole": "camisole", "Tank Top": "tank top", "Sleeveless Top": "sleeveless top",
    "Sleeveless Turtleneck": "sleeveless turtleneck", "Short-Sleeve Top": "short-sleeve top",
    "Long-Sleeve Top": "long-sleeve top", "Long-Sleeve Turtleneck": "turtleneck",
    "Long-Sleeve Mock-Neck Top": "mock-neck top", "Long-Sleeve Round-Neck Top": "round-neck top",
    "Long-Sleeve Bodysuit": "long-sleeve bodysuit", "Tank Bodysuit": "tank bodysuit", "Cardigan": "cardigan",
    "Bolero": "bolero", "Gilet": "gilet", "Leggings": "leggings", "Shorts": "shorts", "Culotte Briefs": "culotte briefs",
}
PLURAL_GARMENTS = {"Leggings", "Shorts", "Culotte Briefs"}   # no "a" in "also as …"

BAG_NAMES = {
    "Pochette in woven leather": "Woven leather pochette",
    "Mini messenger": "Woven leather mini messenger",
    "Medium shopper in woven leather": "Medium woven leather shopper",
    "Woven leather handbag": "Woven leather handbag",
    "Hobo -Woven leather handbag": "Woven leather hobo",
}
# ⚑ mini messenger text says "red coral" but its options are Silver, Black, Taupe: skip until she confirms
FACT_SKIP = {"mini-messenger": ["red coral"]}

# Jewellery tiers (§3.3). A: her own text says Venice. B: Calderara, no Venice. C: no source text.
TIER_A = {"1S117WG", "1R106BA", "1R108", "1R109", "1R111", "1R113", "1R001J", "1R010a", "1R055Q", "1R058b", "1S133M",
          "1S403B", "1S404B", "1S133BG", "1S125N", "1S051", "1S052", "1S055B", "1S118GC", "1S125B"}
TIER_B = {"1R058c", "1R058n", "1R058k", "1R001A", "1R055G", "1R058t", "1R058lv", "1R058u", "1S403X", "1S403N", "1S404X",
          "1S055M", "1S055W", "1S118M"}
TIER_C = {"1R010mm": "Earrings", "1S105J": "Necklace", "Kala Bracelet": "Kala bracelet", "1272H-P": "Earrings",
          "1273H": "Earrings", "1278H": "Earrings", "1V129": "Necklace", "1v106": "Necklace", "3581H": "Necklace",
          "3582H-P": "Necklace", "3583H": "Necklace", "V100/42H": "Necklace"}
TIER_SENTENCE = {
    "A": "Made by hand in Venice by the Italian designer Maria Calderara.",
    "B": "By the Italian designer Maria Calderara.",
    "C": f"Would you like to know more about this piece? Write to us at {EMAIL}.",
}

COLOURS = {
    "Black": "#1f1d1c", "Ivory": "#f3eee2", "Ivony": "#f3eee2", "Grey": "#8d8a86", "Ash-Grey": "#a7a39d", "Ocean": "#2f4f6b",
    "Raisins": "#5b2a3a", "Powder": "#e8cfc6", "Pomegranate": "#8e2433", "Taupe": "#8b7d6b", "Silver": "#c4c4c4",
    "Gold": "#c9a85a", "Camel": "#b5895a", "Dark Brown": "#4a3426", "Beige": "#d9c7a7",
}
LABEL_FIX = {"Ivony": "Ivory", "Small": "S", "Medium": "M", "Large": "L"}

# Her size-conversion chart (SG_new_f2.png), transcribed in full. We make S, M and L.
SIZE_COLS = ["XS", "S", "M", "L", "XL"]
SIZE_CHART_FULL = [
    ("Norway", ["34", "36", "38", "40", "42"]), ("Germany", ["34", "36", "38", "40", "42"]),
    ("France", ["36", "38", "40", "42", "44"]), ("Italy", ["40", "42", "44", "46", "48"]),
    ("UK", ["8", "10", "12", "14", "16"]), ("US", ["2–4", "4–6", "8", "10", "12"]),
    ("Japan", ["7", "9", "11", "13", "15"]), ("Russia", ["42", "44", "46", "48", "50"]),
    ("Australia", ["8", "10", "12", "14", "16"]),
]

# --------------------------------------------------------------------------- copy (truth pass, §3.9)

L = lambda href, text: f'<a href="{href}">{text}</a>'
COLLECTION_COPY = {
    "camisoles": f"<h2>how to wear a camisole</h2><p>A camisole is the most discreet piece we make: thin straps disappear under shirts, knitwear and dresses, and the fine knit adds warmth without bulk. Choose {L('/collections/silk-underwear/', 'pure silk')} for something light and smooth, or {L('/collections/wool-silk-underwear/', 'wool &amp; silk')} for warmth from autumn to spring.</p><p>Want more coverage on the shoulders? Try a {L('/collections/tank-tops/', 'tank top')} or a {L('/collections/short-sleeve-tops/', 'short-sleeve top')}.</p>",
    "tank-tops": f"<h2>a little more coverage</h2><p>Wider shoulder straps make a tank top warmer than a camisole and easier to wear on its own. It sits neatly under blouses, jumpers and jackets, all year.</p><p>For colder days, see our {L('/collections/long-sleeve-tops/', 'long-sleeve tops and turtlenecks')}.</p>",
    "short-sleeve-tops": f"<h2>the in-between piece</h2><p>Short sleeves add warmth to the upper arms while staying invisible under knitwear and jackets, for offices, travel and changeable weather.</p><p>Compare with our {L('/collections/camisoles/', 'camisoles')} and {L('/collections/long-sleeve-tops/', 'long-sleeve tops')}, or read the {L('/pages/wool-silk-guide/', 'fit &amp; fibre guide')}.</p>",
    "long-sleeve-tops": f"<h2>long sleeves, close to the body</h2><p>A long-sleeve top in wool &amp; silk is thin enough to wear under a shirt or a jumper and warm enough for winter. Turtlenecks and mock necks add warmth at the neck and look polished on their own.</p><p>Pair with {L('/collections/leggings-briefs/', 'matching leggings')}, or add a {L('/collections/cardigans-boleros/', 'cardigan or bolero')} on top.</p>",
    "bodysuits": f"<h2>why a bodysuit?</h2><p>A bodysuit stays tucked in all day, so there is no riding up and no extra fabric at the waistband: a smooth line under trousers and skirts.</p><p>Prefer separates? See our {L('/collections/tank-tops/', 'tank tops')} and {L('/collections/long-sleeve-tops/', 'long-sleeve tops')}.</p>",
    "cardigans-boleros": f"<h2>soft knits to wear on top</h2><p>Our cardigans, boleros and gilets are knitted in the same fine wool &amp; silk as our underwear, so they sit smoothly over a {L('/collections/camisoles/', 'camisole')} or a {L('/collections/tank-tops/', 'tank top')}. A bolero covers the shoulders and arms; a cardigan gives full coverage.</p>",
    "leggings-briefs": f"<h2>to wear with your tops</h2><p>Wool &amp; silk leggings add warmth under trousers in winter and are comfortable on their own at home. Culotte briefs and shorts match the {L('/collections/camisoles/', 'camisoles')} and {L('/collections/long-sleeve-tops/', 'tops')} of the same line.</p>",
    "silk-underwear": f"<h2>why pure silk?</h2><p>Silk is one of the lightest natural fibres. It feels smooth and cool to the touch and stays comfortable in warm and cool weather alike. Our pure silk comes as camisoles, tank tops, long-sleeve tops and culotte briefs.</p><p>Want more warmth? Choose {L('/collections/wool-silk-underwear/', 'wool &amp; silk')}, or read the {L('/pages/wool-silk-guide/', 'fit &amp; fibre guide')}.</p>",
    "wool-silk-underwear": f"<h2>the best of both fibres</h2><p>Wool insulates and manages moisture, so you stay warm without overheating. Silk adds softness against the skin. We make two blends, {L('/collections/wool-silk-85-15/', '85% wool · 15% silk')} and {L('/collections/wool-silk-70-30/', '70% wool · 30% silk')}, for every day from autumn to spring.</p><p>Find your style: {L('/collections/camisoles/', 'camisoles')}, {L('/collections/long-sleeve-tops/', 'long-sleeve tops')} or {L('/collections/bodysuits/', 'bodysuits')}.</p>",
    "handbags": f"<h2>what is the tubular method?</h2><p>Instead of weaving flat panels and sewing them together, the leather is woven by hand in a continuous tube, so the bag has no side seams. Every bag is made in Italy.</p><p>Complete the look with {L('/collections/accessories/', 'jewellery by Maria Calderara')}.</p>",
    "accessories": f"<h2>about Maria Calderara</h2><p>Maria Calderara is an Italian designer, and many of her pieces are handmade in Venice: long necklaces, bold bracelets, earrings and rings to wear every day.</p><p>Browse by type: {L('/collections/necklaces/', 'necklaces')}, {L('/collections/bracelets/', 'bracelets')}, {L('/collections/earrings/', 'earrings')} and {L('/collections/rings/', 'rings')}.</p>",
}

HOME_TITLE = "Wool & Silk Underwear and Woven Leather Bags | Closetoskin"
HOME_META = ("Fine-knit underwear in wool & silk, pure silk and cotton, hand-woven Italian leather bags and jewellery by "
             "Maria Calderara. Free delivery in Norway on every order, 14-day returns.")
HANDBAGS_META = ("Hand-woven leather handbags made in Italy using the tubular method: pochette, mini messenger, shopper, "
                 "handbag and hobo. Free delivery in Norway, 14-day returns.")
SHIP_META = "Free delivery in Norway, 14-day returns"

# Fact lines and policy wording (her policy pages). Underwear vs bags/jewellery differ on size wording.
DELIVERY_FACT_NOJS = "Free delivery in Norway · estimated 2–5 days with Posten"
RETURN_FACT_UNDERWEAR = "14 days to return or exchange your size · return postage paid by you"
RETURN_FACT_OTHER = "14 days to return · return postage paid by you"
POLICY_DELIVERY = ("Orders go out Monday to Friday; weekend orders go out the following weekday. Estimated delivery is "
                   "2–5 days within Norway with Posten, which delivers to your local pick-up point and lets you know by SMS or email.")
POLICY_RETURNS_UNDERWEAR = ("14 days to change your mind. Send it back in perfect condition, exactly as you received it, with "
                            "the tag and seal still attached, and we'll refund you or exchange it for another size (subject to stock). "
                            "Return postage is paid by you. A deduction may be made if an item has been handled more than necessary.")
POLICY_RETURNS_OTHER = ("14 days to change your mind. Send it back in perfect condition, exactly as you received it, with "
                        "the tag and seal still attached, and we'll refund you. Return postage is paid by you. A deduction may be "
                        "made if an item has been handled more than necessary.")
POLICY_ABROAD = f"Our online checkout delivers within Norway. Shopping from abroad? Write to {EMAIL}."

# --------------------------------------------------------------------------- parsing


def composition(raw):
    """'85% Wool 15% Silk' -> '85% wool · 15% silk'."""
    return " · ".join(f"{n}% {fibre.lower()}" for n, fibre in re.findall(r"(\d+)\s*%\s*([A-Za-z]+)", raw or ""))


def wool_pct(raw):
    m = re.search(r"(\d+)\s*%\s*wool", raw or "", re.I)
    return int(m.group(1)) if m else 0


def fibre_key(raw):
    """8515 | 7030 | cws | silk, from the composition; None for bags and jewellery."""
    r = (raw or "").lower()
    if not r:
        return None
    if "cotton" in r:
        return "cws"
    w = wool_pct(r)
    if w >= 80:
        return "8515"
    if w >= 60:
        return "7030"
    if "silk" in r:
        return "silk"
    raise ValueError(f"unknown composition: {raw}")


def parse_underwear(title):
    """Store codes like 'Emily_SS' or '909 04 ML' -> (style, group, line)."""
    t = title.replace("Am_lie", "Amélie").replace("_", " ").replace("-", " ")
    toks = t.split()
    low = [x.lower() for x in toks]
    has = lambda *w: any(x in low for x in w)
    if has("culotte"): style, group = "Culotte Briefs", "leggings-briefs"
    elif has("fuseaux"): style, group = "Leggings", "leggings-briefs"
    elif has("short"): style, group = "Shorts", "leggings-briefs"
    elif has("cardigan"): style, group = "Cardigan", "cardigans-boleros"
    elif has("bolero"): style, group = "Bolero", "cardigans-boleros"
    elif has("gilet"): style, group = "Gilet", "cardigans-boleros"
    elif has("body"): style, group = ("Long-Sleeve Bodysuit" if has("ml") else "Tank Bodysuit"), "bodysuits"
    elif has("turtleneck"): style, group = ("Sleeveless Turtleneck", "tank-tops") if has("sm") else ("Long-Sleeve Turtleneck", "long-sleeve-tops")
    elif has("lupetto"): style, group = "Long-Sleeve Mock-Neck Top", "long-sleeve-tops"
    elif has("neckline"): style, group = "Long-Sleeve Round-Neck Top", "long-sleeve-tops"
    elif has("ss"): style, group = "Camisole", "camisoles"
    elif has("sl"): style, group = "Tank Top", "tank-tops"
    elif has("sm"): style, group = "Sleeveless Top", "tank-tops"
    elif has("mm"): style, group = "Short-Sleeve Top", "short-sleeve-tops"
    elif has("ml"): style, group = "Long-Sleeve Top", "long-sleeve-tops"
    else: raise ValueError(f"unknown style: {title}")
    if toks[0][0].isdigit():
        line = "".join(x for x in toks if x.isdigit())[:3]
    else:
        line = toks[0].capitalize() if toks[0].islower() else toks[0]
    return style, group, line


def underwear_name(style, line, fibre):
    garment = SHORT_STYLE[style]
    if line[0].isdigit():
        return f"{line} {'silk' if fibre == 'silk' else 'wool & silk'} {garment}"
    return f"{line} {garment}"


def line_slug(line):
    return re.sub(r"[^a-z0-9]+", "-", line.lower().replace("é", "e")).strip("-") + "-line"


def clean_body(raw):
    """Live descriptions use '*' as bullets and have a few typos; turn them into a tidy list."""
    text = re.sub(r"<[^>]+>", " ", raw or "")
    text = html.unescape(re.sub(r"\s+", " ", text)).strip()
    for a, b in [("tubolar", "tubular"), ("Wi dth", "Width"), ("cmHeight", "cm · Height"), ("cmDepth", "cm · Depth"),
                 ("t.moro", "dark brown"), (", ,", ","), ("Height:", "Height: "), ("Depth:", "Depth: "), ("Width:", "Width: ")]:
        text = text.replace(a, b)
    text = re.sub(r"\s+", " ", text)
    return [p.strip(" .") for p in re.split(r"\s?\*\s?|\. (?=[A-Z])", text) if p.strip(" .")]


def label(v):
    return LABEL_FIX.get(v, v)


def load_catalog():
    """Returns (products, bestsellers). Product dict keys are documented in CONTRACTS.md."""
    data = json.loads((ROOT / "data/catalog.json").read_text())
    products = []
    for i, p in enumerate(data["products"]):
        cat = p["tags"][0] if p["tags"] else "accessories"
        facts = clean_body(p["body_html"])
        style = group = line = tier = fibre = None
        if cat == "underwear":
            fibre = fibre_key(p["material"])
            style, group, line = parse_underwear(p["title"])
            name = underwear_name(style, line, fibre)
            facts = []
            display = name
        elif cat == "handbags":
            name = display = BAG_NAMES[p["title"]]
            skip = FACT_SKIP.get(p["handle"], [])
            facts = [f for f in facts if not any(s in f.lower() for s in skip)]
        else:
            code = p["title"]
            body = " ".join(facts).lower()
            kind = next((k for k in ("necklace", "bracelet", "earrings", "ring") if k in body), None)
            if code in TIER_A or code in TIER_B:
                tier = "A" if code in TIER_A else "B"
                assert kind, f"no type in text for {code}"
                display = f"{kind.capitalize()} by Maria Calderara"
            else:
                tier = "C"
                display = TIER_C[code]
            low = display.lower()
            group = "earrings" if "earring" in low else "bracelets" if "bracelet" in low else "rings" if low.startswith("ring") else "necklaces"
            name = display if display.lower() == code.lower() else f"{display} {code}"
            # her facts, without what the tier sentence already says, and never Venice outside tier A
            facts = [f for f in facts if not (tier != "A" and "venice" in f.lower())
                     and not re.search(r"maria calderara|handmade in venice|made in venice", f, re.I)]
        opts = [o for o in p["options"] if o["name"] != "Title"]
        colour_opt = next((o for o in opts if o["name"].lower().startswith("colo")), None)
        size_opt = next((o for o in opts if o["name"].lower().startswith("size")), None)
        colours = [label(c) for c in colour_opt["values"]] if colour_opt else []
        sizes = [label(s) for s in size_opt["values"]] if size_opt else []
        variants = []
        for v in p["variants"]:
            vals = [label(v.get(k)) for k in ("option1", "option2", "option3") if v.get(k)]
            c = vals[opts.index(colour_opt)] if colour_opt else ""
            s = vals[opts.index(size_opt)] if size_opt else ""
            variants.append({"id": v["id"], "colour": c, "size": s, "price": float(v["price"]), "available": bool(v["available"])})
        prices = [v["price"] for v in variants]
        products.append({
            "i": i, "handle": p["handle"], "code": p["title"], "name": name, "display": display, "cat": cat,
            "group": group, "style": style, "line": line, "model": line, "tier": tier,
            "fibre": fibre, "wool": wool_pct(p["material"]), "material_raw": p["material"], "comp": composition(p["material"]),
            "warmth": FIBRES[fibre]["warmth"] if fibre else None,
            "facts": facts, "colours": colours, "sizes": sizes, "variants": variants, "options": opts,
            "price": min(prices), "available": any(v["available"] for v in variants),
            "images": p["images"], "created": p["created_at"], "url": f"/products/{p['handle']}/",
        })
    names = [p["name"] for p in products]
    dupes = {n for n in names if names.count(n) > 1}
    assert not dupes, f"duplicate product names: {dupes}"
    by_handle = {p["handle"]: p for p in products}
    best = [by_handle[h] for h in data["bestsellers"] if h in by_handle]
    jew = [p for p in products if p["cat"] == "accessories"]
    assert sum(p["tier"] == "A" for p in jew) == 20 and sum(p["tier"] == "B" for p in jew) == 14 and sum(p["tier"] == "C" for p in jew) == 12
    for p in products:
        p["best"] = p in best
    return products, best


def lines(products):
    """{line: [products]} for underwear lines with two or more pieces (15 line pages)."""
    out = {}
    for p in products:
        if p["cat"] == "underwear":
            out.setdefault(p["line"], []).append(p)
    return {k: v for k, v in out.items() if len(v) >= 2}


def card_meta(p):
    """The 14px meta line under a card name (§2.8)."""
    if p["cat"] == "underwear":
        return p["comp"]
    if p["cat"] == "handbags":
        return "Woven leather · made in Italy"
    return p["code"] + (" · handmade in Venice" if p["tier"] == "A" else "")


def alt_text(p):
    return f'{p["display"]}, {card_meta(p).lower()}' if p["cat"] != "accessories" else f'{p["display"]} {p["code"]}'
