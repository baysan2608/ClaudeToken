"""Content pages: fit & fibre guide (§3.5), our story (§3.6), delivery & returns (§3.7), contact, terms and 404 (§3.8).
Owner: WP5 home & pages. Styles: src/css/80-pages.css. Behaviour (finder, 404 strip): src/js/60-home.js."""
import re

from . import config as C
from . import shell
from .data import (FIBRES, FIBRE_ORDER, SIZE_COLS, SIZE_CHART_FULL, WARMTH)
from .home import _Used, finder, apart_cols, SHORT, SLOGAN
from .imagery import art, art_src
from .shell import e, money, bf, crumbs, accordion, copy_email, ICONS

EMAIL = C.EMAIL
ADDR = f'{C.ADDRESS["street"]}, {C.ADDRESS["zip"]} {C.ADDRESS["city"]}, Norway'
MAIL = f'<a href="mailto:{EMAIL}">{EMAIL}</a>'
COPY = f'<button class="copy-btn" type="button" data-copy="{EMAIL}">Copy email</button>'


def _head(h1, lead="", mark=""):
    lead = f'<p class="home-sub long">{lead}</p>' if lead else ""
    return f'<header class="wrap narrow center pg-head">{mark}<h1>{h1}</h1>{lead}</header>'


def _sec(id_, h2, inner, cls="wrap narrow"):
    i = f' id="{id_}"' if id_ else ""
    hid = f"h-{id_}" if id_ else "h-" + re.sub(r"[^a-z]+", "-", h2.lower()).strip("-")
    return f'<section class="pg-sec {cls}"{i} aria-labelledby="{hid}"><h2 id="{hid}">{h2}</h2>{inner}</section>'


# --------------------------------------------------------------------------- FAQ (§3.7), also on the guide


def faq_items(on_guide=False):
    size = '<a href="#size" data-open-size>find my size</a>' if on_guide else '<a href="/pages/wool-silk-guide/#size">find my size</a>'
    guide = '<a href="#care">fit &amp; fibre guide</a>' if on_guide else '<a href="/pages/wool-silk-guide/#care">fit &amp; fibre guide</a>'
    return [
        ("how long does delivery take?", "Delivery within Norway is free on every order. Estimated delivery is 2–5 days with Posten. "
         "Orders go out Monday to Friday; weekend orders go out the following weekday.", ""),
        ("do you ship outside Norway?", f"Our online checkout delivers within Norway for now. Shopping from abroad? Write to {MAIL} "
         "and we'll help you.", COPY),
        ("can I return or exchange?", "Yes, within 14 days of delivery, in perfect condition with the tag and seal still attached. "
         "We exchange to another size, subject to stock. Return postage is paid by you.", ""),
        ("what is your underwear made of?", "Natural fibres: 85% wool / 15% silk, 70% wool / 30% silk, 100% silk, and "
         "48% cotton / 44% wool / 8% silk. The exact blend is on every product page.", ""),
        ("how do I choose my size?", f"Our underwear comes in S, M and L. Use {size} to convert from your usual size in Norway and "
         "eight other countries. Not sure? Write to us. You can exchange your size within 14 days.", ""),
        ("how do I care for wool and silk?", f"Always follow the label in your garment. Our {guide} has general advice for wool and silk.", ""),
    ]


def faq_html(on_guide=False):
    return '<div class="pg-faq">' + "".join(accordion(q, f"<p>{a}</p>{f'<p>{x}</p>' if x else ''}") for q, a, x in faq_items(on_guide)) + "</div>"


def faq_ld():
    strip = lambda s: re.sub(r"<[^>]+>", "", s)
    return {"@context": "https://schema.org", "@type": "FAQPage", "mainEntity": [
        {"@type": "Question", "name": q[0].upper() + q[1:], "acceptedAnswer": {"@type": "Answer", "text": strip(a)}}
        for q, a, _ in faq_items()]}


# --------------------------------------------------------------------------- guide (§3.5)

TEXTURES = [("story-knit", "Close-up of a fine navy knit in wool and silk", "the knit: 85% wool · 15% silk"),
            ("story-lace-40", "Close-up of the lace on an ivory camisole", "the lace on an Arianna camisole"),
            ("story-weave", "Close-up of hand-woven dark brown leather", "the weave of our leather bags")]


def _textures(used, captions=True):
    out = []
    for name, alt, cap in TEXTURES:
        img = art(used.art(name), alt, "(max-width:699px) 30vw, 380px")
        c = f'<figcaption class="small">{e(cap)}</figcaption>' if captions else ""
        out.append(f'<figure><div class="frame home-fit pg-sq">{img}</div>{c}</figure>')
    return out


def scale(n):
    return '<span class="home-sc" aria-hidden="true">' + "".join('<i class="on"></i>' if i < n else "<i></i>" for i in range(4)) + "</span>"


def size_table():
    head = "".join(f'<th scope="col">{s}</th>' for s in SIZE_COLS)
    body = "".join(f'<tr><th scope="row">{c}</th>' + "".join(f"<td>{v}</td>" for v in vals) + "</tr>" for c, vals in SIZE_CHART_FULL)
    return (f'<div class="pg-size wm" id="size-chart">{bf("bf bf--wm")}<div class="tbl-wrap"><table class="tbl">'
            f'<caption class="small">our size chart · we make S, M and L</caption><thead><tr><th scope="col">country</th>{head}</tr></thead>'
            f'<tbody>{body}</tbody></table></div></div>')


def build_guide(products):
    used = _Used("/pages/wool-silk-guide/")
    under = [p for p in products if p["cat"] == "underwear"]
    rows = ""
    for k in FIBRE_ORDER:
        f, pool = FIBRES[k], [p for p in under if p["fibre"] == k]
        lines = []
        for p in pool:
            if p["line"] not in lines:
                lines.append(p["line"])
        rows += (f'<tr><th scope="row"><a class="btn-text" href="/collections/{f["slug"]}/">{e(pool[0]["comp"])}</a></th>'
                 f'<td>{f["sentence"]}</td><td class="num">{len(pool)}</td>'
                 f'<td class="num">{money(min(p["price"] for p in pool)).replace(" ", "&nbsp;")}</td><td>{e(", ".join(lines))}</td></tr>')
    table = (f'<div class="tbl-wrap pg-cmp"><table class="tbl"><thead><tr><th scope="col">composition</th><th scope="col">how it feels</th>'
             f'<th scope="col">pieces</th><th scope="col">from</th><th scope="col">lines</th></tr>'
             f'</thead><tbody>{rows}</tbody></table></div>')
    tex = '<div class="pg-texs">' + "".join(_textures(used)) + "</div>"
    order = sorted(FIBRE_ORDER, key=lambda k: FIBRES[k]["scale"])
    warm = "".join(f'<li><span>{FIBRES[k]["label"]}<span class="small"> · {FIBRES[k]["warmth"]}</span></span>{scale(FIBRES[k]["scale"])}</li>'
                   for k in order)
    assert [FIBRES[k]["warmth"] for k in order] == WARMTH
    jump = [("fibres", "the four fibres"), ("warmth", "warmth"), ("size", "finding your size"), ("care", "care"),
            ("feels-right", "which one feels right?")]
    jumps = '<nav class="wrap narrow" aria-label="On this page"><ul class="chips pg-jump">' + "".join(
        f'<li><a class="chip" href="#{i}">{t}</a></li>' for i, t in jump) + "</ul></nav>"
    care = ["hand wash in cool water with a mild wool or silk detergent", "skip fabric softener and bleach",
            "don't wring; press out water in a towel", "dry flat, away from radiators and direct sunlight", "air wool between wears"]
    body = f'''{crumbs([("home", "/"), ("fit & fibre guide", None)])[0]}
{_head("fit &amp; fibre guide", "How our four blends feel, how to find your size, and how to care for wool and silk.")}
{jumps}
{_sec("fibres", "the four fibres", table + tex)}
{_sec("warmth", "warmth, by wool content", f'<ol class="pg-rows">{warm}</ol><p class="small">This scale follows how much wool each blend contains; it is not a laboratory rating.</p>')}
{_sec("size", "finding your size", f'<p><a class="btn" href="#size-chart" data-open-size>Find my size</a></p>{size_table()}'
      f'<p>We make S, M and L. Not sure? Write to us at {MAIL}, Monday to Friday 08–16, and we\'ll help you choose.</p><p>{COPY}</p>')}
{_sec("care", "caring for wool &amp; silk", '<p>General advice: always follow the label in your garment.</p><ul class="pg-list">'
      + "".join(f"<li>{c}</li>" for c in care) + "</ul>")}
{_sec("feels-right", "which one feels right?", finder(products, size_href="#size"))}
{_sec("faq", "good to know", faq_html(on_guide=True))}'''
    _, ld = crumbs([("home", "/"), ("fit & fibre guide", None)])
    shell.page("/pages/wool-silk-guide/", "Fit & Fibre Guide: Wool & Silk, Sizes and Care | Closetoskin",
               "How our four blends of wool, silk and cotton feel, how to find your size in S, M and L, and how to care for wool and silk.",
               body, ld=[ld], size=True, cls="pg")


# --------------------------------------------------------------------------- our story (§3.6)

ABOUT_STARTED = [
    "Closetoskin was founded in 2009 on the principle that men and women want to feel comfortable and trendy in modern clothing. "
    "Closetoskin is geared to answer the needs of the contemporary customer, one who has a demanding and versatile lifestyle: "
    "sophisticated, urban and discriminating, yet seeking comfort and value.",
    "Our customers are citizens of the globe. We believe that each of us has the responsibility and the power to make a difference. "
    "We are responsible for the choices we make. People today want to spend more time with their families and to give them the very "
    "best. They are fashion conscious but prefer to be comfortable in their clothes. We are concerned about nature and the environment "
    "and want to do our share; hence the foundation of our products is natural materials – wool, silk, cotton.",
    "Our concept is simple. To provide our customers with simple, comfortable, modern designs of basic wear. To have returning "
    "customers who value our choice and quality and who will not have to think twice about choosing us.",
]
ABOUT_PHILOSOPHY = (
    "Closetoskin originated from a passion for beautiful things which are natural and long-lasting. As children of the Caribbean sea, "
    "our greatest passion is to float in its waters, and that feeling of silk against the body is what makes us feel at home. "
    "Closetoskin is a dynamic entrepreneurial spirit and attitude that is shared by our employees, our partners and our consumers. "
    "We hope that our customers will become a part of our family and that together we will dare to do things differently, serving "
    "ourselves and the universe. We know that we can and will make a difference, and we hope that you will join us, individually and "
    "collectively.")
ABOUT_PEOPLE = ("We are a group of friends who studied in London some 30 years ago and lived passionately then. We love style, "
                "luxury and simplicity. Our children call us conventional, yet they raid our wardrobes.")
# all ten of her lines, in her order; she set two of them as headings
ITS_ABOUT = [("it's about naturalness", ["it's about feeling wonderful in whatever you are wearing/doing", "it's about knowing what you want",
                                         "it's about luxury, quality, simplicity and style", "it's about lifestyle clothing"]),
             ("it's about you", ["it's about creativity and continuity", "it's about necessity",
                                 "it's about giving the perfect, unforgettable gift", "it's about living"])]


def build_about(products):
    used = _Used("/pages/about-us/")
    strip = art(used.art("about-hands"), "Hands resting on an ivory fine-knit camisole", "(max-width:1023px) calc(100vw - 40px), 920px")
    started = "".join(f'<p class="long">{p}</p>' for p in ABOUT_STARTED)
    people = _sec("people", "people", f'<p class="long">{ABOUT_PEOPLE}</p>') if C.ABOUT_PEOPLE else ""
    its = "".join(f'<div><h3>{h}</h3><ul class="pg-rows">' + "".join(f"<li>{x}</li>" for x in xs) + "</ul></div>" for h, xs in ITS_ABOUT)
    body = f'''{crumbs([("home", "/"), ("our story", None)])[0]}
{_head("our story", mark=bf("bf bf--mark bf--grey"))}
<div class="wrap pg-sec"><div class="frame home-fit pg-strip">{strip}</div></div>
<blockquote class="wrap narrow center statement pg-quote pg-sec"><p>“that feeling of <span class="ink">silk</span> against the body is what makes us feel at home.”</p></blockquote>
{_sec("started", "how we started", started)}
{_sec("philosophy", "our philosophy", f'<p class="statement pg-quote">a concept, a philosophy, a lifestyle, an aesthetic and a style</p><p class="long">{ABOUT_PHILOSOPHY}</p>')}
{people}
{_sec("apart", "what sets us apart", '<div class="pg-texs">' + "".join(_textures(used, captions=False)) + "</div>" + apart_cols())}
{_sec("its-about", "it's about…", f'<div class="pg-two">{its}</div>')}
{_sec("touch", "get in touch with us!", f'<p>{copy_email()}</p><p>{C.HOURS}</p><p>{ADDR}</p>')}
<div class="pg-sec"><section class="band--taupe sec"><div class="wrap center"><p class="home-slogan home-sub">{SLOGAN}</p>
<a class="btn btn--taupe" href="/collections/underwear/">Shop underwear</a></div></section></div>'''
    _, ld = crumbs([("home", "/"), ("our story", None)])
    shell.page("/pages/about-us/", "Our story | Closetoskin",
               "Closetoskin was founded in 2009 from a passion for beautiful things which are natural and long-lasting: underwear "
               "in wool, silk and cotton, woven leather bags and jewellery by Maria Calderara.",
               body, active="/pages/about-us/", ld=[ld, shell.ORG_LD], og_image=C.SITE_URL + art_src("about-hands"), cls="pg")


# --------------------------------------------------------------------------- delivery & returns (§3.7)


def build_shipping(products):
    intl = ""
    if C.INTERNATIONAL:
        intl = ('<tr><td>Europe</td><td>UPS International Economy</td><td>estimated 2–5 days</td><td>at checkout</td></tr>'
                '<tr><td>rest of the world</td><td>UPS International Economy</td><td>estimated 4–10 days</td><td>at checkout</td></tr>')
    table = ('<div class="tbl-wrap"><table class="tbl"><thead><tr><th scope="col">destination</th><th scope="col">carrier</th>'
             '<th scope="col">delivery</th><th scope="col">cost</th></tr></thead><tbody>'
             f'<tr><td>Norway</td><td>Posten</td><td>estimated 2–5 days</td><td>free</td></tr>{intl}</tbody></table></div>')
    abroad = (f"<p>Our online checkout delivers within Norway for now. Shopping from abroad? Write to {MAIL} and we'll help you.</p><p>{COPY}</p>"
              if not C.INTERNATIONAL else
              "<p>International orders are shipped with UPS International Economy. Customers outside Norway shop tax-free and are "
              "responsible for any import duties and taxes in their country.</p>")
    returns = ["Return or exchange within 14 days of delivery, in perfect condition, exactly as you received it, with the tag and seal still attached.",
               "We exchange into a different size once we receive your return, subject to stock.",
               "Refunds go back to the card you paid with. A deduction may be made if an item has been handled more than necessary.",
               "Return postage is paid by you. The same policy applies during sales.",
               f"Send your return to Closetoskin, {ADDR}.",
               "Closetoskin does not pay shipping costs for uncollected packages."]
    body = f'''{crumbs([("home", "/"), ("delivery & returns", None)])[0]}
{_head("delivery &amp; returns", "Free delivery in Norway on every order, and 14 days to change your mind.")}
{_sec("delivery", "delivery", table + '<p>Orders go out Monday to Friday; weekend orders go out the following weekday. Posten delivers to your local '
      'pick-up point and lets you know by SMS or email when your parcel is ready.</p>'
      '<p class="pg-eta">Free delivery in Norway · estimated <span data-eta>2–5 days with Posten</span></p>')}
{_sec("abroad", "outside Norway", abroad)}
{_sec("returns", "returns &amp; exchanges", '<ul class="pg-list">' + "".join(f"<li>{r}</li>" for r in returns) + "</ul>")}
{_sec("prices", "prices &amp; VAT", "<p>All prices are in NOK and include 25% Norwegian VAT. Delivery within Norway is always free.</p>")}
{_sec("faq", "good to know", faq_html())}'''
    _, ld = crumbs([("home", "/"), ("delivery & returns", None)])
    shell.page("/pages/shipping-returns/", "Delivery & Returns | Closetoskin",
               "Free delivery on every order in Norway, estimated 2–5 days with Posten. 14 days to return or exchange. All prices include VAT.",
               body, ld=[ld, faq_ld()], cls="pg")


# --------------------------------------------------------------------------- contact, terms, 404 (§3.8)


def build_contact(products):
    off = " disabled" if C.PREVIEW else ""
    note = (f'<p class="small pg-note">This form works on the live shop. In this preview, write to us at {EMAIL}.</p>' if C.PREVIEW else "")
    form = f'''<form class="pg-form" data-live-form action="{C.SHOP_URL}/contact#contact_form" method="post" accept-charset="UTF-8">
<input type="hidden" name="form_type" value="contact"><input type="hidden" name="utf8" value="✓">
<fieldset{off}><legend class="sr-only">Contact form</legend>
<label class="field"><span>Name</span><input class="input" name="contact[name]" autocomplete="name"></label>
<label class="field"><span>Email *</span><input class="input" type="email" name="contact[email]" autocomplete="email" required></label>
<label class="field"><span>Phone number</span><input class="input" type="tel" name="contact[phone]" autocomplete="tel"></label>
<label class="field"><span>Comment</span><textarea class="input" name="contact[body]" rows="5"></textarea></label>
<button class="btn" type="submit">Send</button>
</fieldset>{note}</form>'''
    body = f'''{crumbs([("home", "/"), ("contact", None)])[0]}
{_head("contact us")}
<div class="wrap pg-two pg-sec">
<section aria-labelledby="h-touch"><h2 id="h-touch">get in touch with us!</h2>
<p>{copy_email()}</p><p>Mon–Fri 08:00–16:00 CET</p><p>Closetoskin, {ADDR}</p></section>
{form}
</div>'''
    _, ld = crumbs([("home", "/"), ("contact", None)])
    shell.page("/pages/contact/", "Contact | Closetoskin",
               "Questions about sizes, orders or returns? Write to info@closetoskin.com, Monday to Friday 08–16 CET.",
               body, ld=[ld], cls="pg")


def build_terms(products):
    intl = (" Customers outside Norway shop tax-free and are responsible for any import duties and taxes in their country. Parcels "
            "returned because of unpaid customs charges are refunded minus any costs incurred." if C.INTERNATIONAL else "")
    paypal = "https://www.paypal.com/no/webapps/mpp/ua/legalhub-full?locale.x=en_us"
    secs = [
        ("privacy", f"<p>Personal information you share with Closetoskin is used only to fulfil your order and give you the best service. "
         f"We never share your details with third parties without your consent. You may ask to see, correct or delete your information "
         f"at any time by writing to {MAIL}.</p>"),
        ("orders", "<p>You'll receive an automatic email confirming your order. If an item turns out to be out of stock, we'll contact "
         "you and offer to cancel the order. Colours on screen may differ slightly from the actual product.</p>"),
        ("prices &amp; payment", f"<p>Prices are stated in NOK including 25% Norwegian VAT. Delivery within Norway is free. Prices are "
         f"fixed at the time you place your order.{intl}</p><p>We use PayPal payment services as our payment gateway to complete your "
         f"purchase; the order amount is captured from your card as soon as your order has been placed and approved. If you want to "
         f"cancel your order, please contact us and we will issue a refund to your account. For more insight, you may also want to read "
         f'<a href="{paypal}" rel="noopener">PayPal\'s terms of service</a>.</p>'),
        ("delivery", '<p>See <a href="/pages/shipping-returns/">delivery &amp; returns</a>. Closetoskin does not cover shipping costs '
         "for uncollected packages.</p>"),
        ("complaints", f"<p>We welcome feedback. If you wish to complain, write to {MAIL} stating clearly that it's a complaint. "
         "We aim to respond within a few working days.</p>"),
        ("contact", f"<p>{copy_email()}</p><p>{C.HOURS}</p><p>{ADDR}</p>"),
    ]
    inner = "".join(f'<section class="pg-sec" aria-labelledby="t-{i}"><h2 id="t-{i}">{h}</h2>{b}</section>' for i, (h, b) in enumerate(secs))
    body = f'''{crumbs([("home", "/"), ("terms & conditions", None)])[0]}
{_head("terms &amp; conditions")}
<div class="wrap narrow"><p class="long">The Closetoskin web shop at closetoskin.com is operated by Sommerfugl Consult (org. no. 813 728 362).
These terms govern the use of the web shop.</p>{inner}</div>'''
    _, ld = crumbs([("home", "/"), ("terms & conditions", None)])
    shell.page("/pages/terms-conditions/", "Terms & Conditions | Closetoskin",
               "Terms and conditions, privacy, prices, payment and delivery for the Closetoskin web shop.", body, ld=[ld], cls="pg")


def build_404(products):
    body = f'''<div class="wrap narrow center wm sec pg-404">{bf("bf bf--wm")}
<h1>we couldn't find this page</h1>
<form class="menu__search" role="search" action="/search/" data-search-form>
<input name="q" type="search" aria-label="Search the shop" placeholder="search wool, silk, camisole…" autocomplete="off">
<button type="submit" aria-label="Search">{ICONS["search"]}</button></form>
<p class="chips pg-act"><a class="btn" href="/collections/underwear/">Shop underwear</a><a class="btn btn--outline" href="/pages/about-us/">Our story</a></p>
</div>
<section class="wrap pg-rv" id="pg-rv" aria-label="recently viewed" hidden></section>'''
    shell.page("/404.html", "Page not found | Closetoskin", "This page could not be found.", body, index=False, cls="pg")


def build(products, best):
    build_guide(products)
    build_about(products)
    build_shipping(products)
    build_contact(products)
    build_terms(products)
    build_404(products)
