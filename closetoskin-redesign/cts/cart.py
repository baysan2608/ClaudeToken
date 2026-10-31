"""Cart drawer markup (§2.5, F12). Owner: WP3 cart. Behaviour lives in src/js/20-cart.js, styles in src/css/60-cart.css.

The drawer is the only place lines are edited. It is rendered hidden into every page by shell.page(); with JS off the header
cart link goes to the live store's /cart instead. Wording is "cart" everywhere (never "bag")."""
import json

from . import config as C
from .data import COLOURS
from .shell import ICONS, bf, e

# small print under the summary (spec §2.5, word for word); the address is a link plus a [Copy email] button (F18)
SMALL_PRINT = ("14 days to return or exchange · return postage paid by you. Our online checkout delivers within Norway. "
               f'Shopping from abroad? Write to <a href="mailto:{C.EMAIL}">{C.EMAIL}</a> and we\'ll help.')


def _colours():
    """Colour name -> swatch hex for the 14px square beside each line's colour select (labels as shown, Ivony fixed)."""
    return json.dumps({k: v for k, v in COLOURS.items() if k != "Ivony"}, separators=(",", ":"))


# Line and "goes well with" templates for 20-cart.js (inert text, never parsed as HTML until filled). {key} placeholders
# receive escaped values; {each}, {o}, {s} and {dis} receive markup the script builds.
LINE_TPL = ('<li data-id="{id}"><img src="{i}" alt="" width="80" height="100" loading="lazy"><div>'
            '<p class="cart-top"><a href="{u}">{t}</a><span class="num">{lt}</span></p>{each}<div class="cart-opts">{o}</div>'
            '<div class="cart-row"><span class="cart-step" role="group" aria-label="Quantity, {t}">'
            f'<button type="button" data-d="-1" aria-label="One fewer"{{dis}}>{ICONS["minus"]}</button><span class="num">{{q}}</span>'
            f'<button type="button" data-d="1" aria-label="One more">{ICONS["plus"]}</button></span>'
            '<button class="btn-text" type="button" data-rm>Remove</button></div></div></li>')
SELECT_TPL = '<span class="cart-sel">{pre}<select class="input" data-k="{k}" aria-label="{l}, {t}">{o}</select></span>'
PICK_TPL = ('<li data-h="{h}" data-c="{c}"><a href="{u}"><img src="{i}" alt="" width="56" height="70" loading="lazy">'
            '<span>{n}<span class="small">{m}</span></span></a><div class="cart-ra">{s}'
            '<button class="btn btn--outline" type="button" data-add>{b}</button></div></li>')


def drawer():
    gift = ('<div class="cart-gift"><label for="cart-note">Add a gift message</label>'
            '<textarea class="input" id="cart-note" maxlength="200" rows="3" aria-describedby="cart-note-n"></textarea>'
            '<p class="micro" id="cart-note-n">Up to 200 characters, added to your order as a note.</p></div>') if C.GIFT_NOTE else ""
    pay = f'<p class="micro">Payment: {e(C.PAYMENT_NOTE)}</p>' if C.PAYMENT_NOTE else ""
    off = '<p class="small cart-off" id="cart-off" aria-live="polite"></p>' if C.PREVIEW and not C.DEMO_CHECKOUT else ""
    return f'''<div class="dlg dlg--right cart" id="cart" role="dialog" aria-modal="true" aria-labelledby="cart-h" data-colours="{e(_colours())}" hidden>
<div class="dlg__head"><h2 id="cart-h">your cart</h2><button class="icon-btn" type="button" data-dlg-close aria-label="Close cart">{ICONS["close"]}</button></div>
<p class="cart-added" id="cart-added" aria-live="polite">{bf("bf")}<span></span></p>
<div class="dlg__body">
<ul class="cart-lines" id="cart-lines" aria-label="Pieces in your cart" hidden></ul>
{gift}
<section class="cart-recs" id="cart-recs" aria-labelledby="cart-recs-h" hidden><h3 id="cart-recs-h">goes well with</h3><ul></ul></section>
<div class="cart-empty" id="cart-empty"><div class="wm">{bf("bf bf--wm")}<h3>your cart is empty</h3><p>A good place to start:</p>
<ul><li><a href="/collections/bestsellers/">Shop our bestsellers</a></li><li><a href="/collections/underwear/">Shop underwear</a></li>
<li><a href="/#feels-right">Which one feels right?</a></li></ul></div>
<div class="cart-rvw" id="cart-rvw" hidden><h3>recently viewed</h3><div id="cart-rv"></div></div></div>
<div class="cart-print"><p class="micro">{SMALL_PRINT}</p><button class="copy-btn" type="button" data-copy="{C.EMAIL}">Copy email</button>{pay}</div>
</div>
<div class="dlg__foot cart-sum" id="cart-sum" hidden>
<p class="cart-sub"><span>Subtotal</span><span class="num" id="cart-total"></span></p>
<p class="small">Delivery in Norway · free · estimated <span data-eta>2–5 days with Posten</span></p>
<p class="small">Prices include 25% VAT</p>
<a class="btn btn--block" id="checkout" href="{C.SHOP_URL}/cart">Go to checkout</a>{off}
<button class="btn-text cart-cont" type="button" data-dlg-close>Continue shopping</button>
</div>
<script type="text/x-tpl" id="cart-tl">{LINE_TPL}</script><script type="text/x-tpl" id="cart-tr">{PICK_TPL}</script><script type="text/x-tpl" id="cart-ts">{SELECT_TPL}</script>
</div>'''
