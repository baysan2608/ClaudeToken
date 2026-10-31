"""Demo checkout /checkout/ (review copy only; built when config.DEMO_CHECKOUT). Owner: WP3 cart.

A custom, animated checkout in her brand that runs entirely in the browser: details -> delivery -> payment -> confirmation.
Nothing leaves the page: no fetch, no form submission, no card fields, nothing stored. Behaviour: src/js/90-demo-checkout.js,
styles: src/css/90-demo-checkout.css (both bundled only in DEMO_CHECKOUT builds)."""
from . import shell
from .shell import ICONS, bf, e

NOTICE = "Preview checkout · nothing is charged, sent or stored"
# an obviously fictional Norwegian sample person ("Kari Nordmann" is Norway's Jane Doe); every field is editable
SAMPLE = [
    # id, label, input type, sample value, error text, extra attributes
    ("email", "Email", "email", "kari.nordmann@example.com", "Please enter an email address, like name@example.com", ""),
    ("name", "Full name", "text", "Kari Nordmann", "Please enter your name", ""),
    ("address", "Address", "text", "Eksempelveien 1", "Please enter a street address", ""),
    ("postcode", "Postcode", "text", "0150", "Please enter a 4-digit postcode", ' inputmode="numeric" maxlength="4"'),
    ("city", "Town or city", "text", "Oslo", "Please enter a town or city", ""),
    ("phone", "Phone", "tel", "+47 000 00 000", "Please enter an 8-digit phone number", ""),
]
STEPS = ["your details", "delivery", "payment", "confirmation"]
PAY = [("card", "Card"), ("vipps", "Vipps"), ("klarna", "Klarna"), ("paypal", "PayPal")]
ERR_ICON = ('<svg class="co-ei" viewBox="0 0 16 16" aria-hidden="true"><path fill="none" stroke="currentColor" stroke-width="1.5" '
            'd="M8 1.5 15 14.5H1z"/><path stroke="currentColor" stroke-width="1.5" d="M8 6v4.5M8 11.8v1.4"/></svg>')


def _field(fid, label, typ, value, err, extra):
    return (f'<div class="co-f co-f--{fid}"><label for="co-{fid}">{label}</label>'
            f'<input class="input" id="co-{fid}" name="{fid}" type="{typ}" value="{e(value)}" autocomplete="off" spellcheck="false" '
            f'required aria-describedby="co-{fid}-e"{extra}>'
            f'<p class="co-err" id="co-{fid}-e" hidden>{ERR_ICON}<span>{e(err)}</span></p></div>')


def _steps():
    cur = ' aria-current="step"'
    lis = "".join(f'<li{cur if i == 0 else ""}><span class="co-steps__n num">{i + 1}</span>'
                  f'<span class="co-steps__t">{t}</span></li>' for i, t in enumerate(STEPS))
    return (f'<ol class="co-steps" id="co-steps" aria-label="Checkout steps">{lis}</ol>'
            f'<p class="co-steps__now small" aria-hidden="true">step <span data-co-n>1</span> of 4 · <span data-co-t>{STEPS[0]}</span></p>')


def _back(to, text):
    return f'<button class="btn-text co-prev" type="button" data-co-go="{to}">{ICONS["back"]}{text}</button>'


def _details():
    fields = "".join(_field(*f) for f in SAMPLE)
    return f'''<section class="co-step" data-step="1" aria-labelledby="co-h1">
<h2 id="co-h1" tabindex="-1">your details</h2>
<p class="small co-intro">Filled in with a sample person, Kari Nordmann. Change anything you like: nothing you type is saved or sent.</p>
<div class="co-fields">{fields}</div>
<button class="btn btn--block" type="submit">Continue to delivery</button>
</section>'''


def _delivery():
    return f'''<section class="co-step" data-step="2" aria-labelledby="co-h2" hidden>
<h2 id="co-h2" tabindex="-1">delivery</h2>
<fieldset><legend class="sr-only">Delivery method</legend>
<input class="vh" type="radio" name="ship" id="co-posten" value="posten" checked>
<label class="co-opt" for="co-posten"><span class="co-opt__t">Posten · to your local pick-up point · free</span>
<span class="small">Estimated <span data-eta>2–5 days with Posten</span></span></label>
</fieldset>
<p class="small co-gap">Posten delivers to your local pick-up point and lets you know by SMS or email when your parcel is there.</p>
<div class="co-to"><p class="small"><span class="co-k">Delivering to</span> <span data-co-addr></span></p>
<button class="btn-text" type="button" data-co-go="1">Change</button></div>
<button class="btn btn--block" type="submit">Continue to payment</button>
{_back(1, "back to your details")}
</section>'''


def _payment():
    opts = "".join(f'<input class="vh" type="radio" name="pay" id="co-pay-{k}" value="{k}"{" checked" if k == "card" else ""}>'
                   f'<label class="co-opt co-opt--pay" for="co-pay-{k}">{t}</label>' for k, t in PAY)
    return f'''<section class="co-step" data-step="3" aria-labelledby="co-h3" hidden>
<h2 id="co-h3" tabindex="-1">payment</h2>
<fieldset><legend>How would you like to pay?</legend><div class="co-pays">{opts}</div></fieldset>
<p class="micro co-gap">Payment options shown are a proposal for the live checkout; the shop's terms currently name PayPal.</p>
<div class="co-paybox" data-co-panel="card">
<div class="co-card" role="img" aria-label="Sample card •••• •••• •••• 4242 · demo card"><span class="co-card__no num">•••• •••• •••• 4242</span>
<span class="co-card__foot"><span data-co-name>Kari Nordmann</span><span>demo card</span></span></div>
<p class="small">In this preview a sample card stands in, so there is nothing to type.</p></div>
<div class="co-paybox" data-co-panel="other" hidden><p class="small">In the live shop you would continue to <span data-co-pname>Vipps</span> to pay. Here, nothing happens outside this page.</p></div>
<button class="btn btn--block co-paybtn" type="submit"><span data-co-paylabel>Pay <span class="num" data-co-total></span></span></button>
<p class="micro co-free">Preview: nothing is charged.</p>
{_back(2, "back to delivery")}
</section>'''


def _done():
    return f'''<section class="co-step co-done" data-step="4" aria-labelledby="co-h4" hidden>
<div class="co-mark">{bf("bf co-bf")}</div>
<h2 id="co-h4" tabindex="-1">thank you, <span data-co-first>Kari</span></h2>
<p class="co-ok"><svg class="co-check" viewBox="0 0 24 24" aria-hidden="true"><path d="m5 12 5 5 9-10"/></svg>
<span>Demo order <span class="num" data-co-no></span> placed</span></p>
<dl class="co-facts">
<div><dt>Estimated delivery</dt><dd><span data-eta>2–5 days with Posten</span>, with Posten to your local pick-up point</dd></div>
<div><dt>Delivering to</dt><dd data-co-addr></dd></div>
<div><dt>Payment</dt><dd><span data-co-paid>Card</span> · demo, nothing charged</dd></div>
</dl>
<p class="co-mail">In the live shop, a confirmation would be sent to <span data-co-mail></span>.</p>
<p class="small">This was a preview: nothing was charged, sent or stored, and your cart is now empty.</p>
<a class="btn co-home" href="/">Back to the shop</a>
</section>'''


def _summary():
    return f'''<aside class="co-sum" id="co-sum" aria-labelledby="co-sum-h">
<button class="co-sum__btn" type="button" aria-expanded="false" aria-controls="co-sum-body"><span data-co-show>show order summary</span>
<span class="num" data-co-total></span>{ICONS["chevron"]}</button>
<div class="co-sum__body" id="co-sum-body">
<h2 id="co-sum-h">order summary</h2>
<ul class="co-lines" id="co-lines"></ul>
<dl class="co-tot"><div><dt>Subtotal</dt><dd class="num" data-co-sub></dd></div><div><dt>Delivery</dt><dd>Free</dd></div>
<div class="co-tot__all"><dt>Total</dt><dd class="num" data-co-total></dd></div></dl>
<p class="micro">incl. 25% VAT <span class="num" data-co-vat></span></p>
</div>
</aside>'''


def build(products, best):
    body = f'''<div class="co-note" role="note"><p>{NOTICE}</p></div>
<div class="wrap co" id="co">
<p class="co-back"><a href="/" data-open-cart>{ICONS["back"]}back to cart</a></p>
<h1 class="sr-only">checkout</h1>
<noscript><p class="co-nojs">This preview checkout runs in your browser and needs JavaScript to read your cart. Nothing is charged, sent or stored.</p></noscript>
<div class="co-grid" id="co-grid">
{_summary()}
<div class="co-main">
{_steps()}
<p class="sr-only" id="co-live" aria-live="polite"></p>
<form class="co-form" id="co-form" method="dialog" novalidate autocomplete="off">
{_details()}
{_delivery()}
{_payment()}
</form>
{_done()}
</div>
</div>
<div class="co-empty wm" id="co-empty" hidden>{bf("bf bf--wm")}
<h2>your cart is empty</h2><p>Add a piece or two to your cart first, then try the preview checkout from there.</p>
<a class="btn" href="/collections/bestsellers/">Shop our bestsellers</a>
<p><a class="co-alt" href="/collections/underwear/">Shop underwear</a></p></div>
</div>'''
    shell.page("/checkout/", "Checkout preview | Closetoskin", "A preview of the Closetoskin checkout. Nothing is charged, sent or stored.",
               body, index=False, cls="co-page")
