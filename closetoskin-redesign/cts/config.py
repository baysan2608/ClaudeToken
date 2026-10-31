"""Build settings, read from the environment. See README for the flag table."""
import datetime
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DIST = ROOT / os.environ.get("DIST", "dist")
SITE_URL = os.environ.get("SITE_URL", "https://www.closetoskin.com").rstrip("/")
SHOP_URL = "https://www.closetoskin.com"          # real Shopify store: cart permalinks and checkout
NOINDEX = os.environ.get("NOINDEX") == "1"
CDN = "https://cdn.shopify.com"
BRAND = "Closetoskin"
EMAIL = "info@closetoskin.com"
HOURS = "Mon–Fri 08–16 CET"
HOURS_SHORT = "Mon–Fri 08–16"
ADDRESS = {"street": "Nordengveien 23b", "zip": "0755", "city": "Oslo", "country": "NO"}
INSTAGRAM = "https://www.instagram.com/closetoskin_/"
FACEBOOK = "https://www.facebook.com/closetoskin"
SOCIAL = [INSTAGRAM, FACEBOOK]

TODAY = datetime.date.fromisoformat(os.environ["BUILD_DATE"]) if os.environ.get("BUILD_DATE") else datetime.date.today()


def _flag(name, default="0"):
    return os.environ.get(name, default) == "1"


_xmas = datetime.date(TODAY.year, 10, 25) <= TODAY <= datetime.date(TODAY.year, 12, 24)
SEASON = os.environ.get("SEASON", "xmas" if _xmas else "")
QUICK_ADD = _flag("QUICK_ADD", "1")
PHONE_QUICK_ADD = _flag("PHONE_QUICK_ADD")
GIFT_NOTE = _flag("GIFT_NOTE")
PAYMENT_NOTE = os.environ.get("PAYMENT_NOTE") or None        # e.g. "PayPal"
XMAS_LAST_ORDER = os.environ.get("XMAS_LAST_ORDER") or None  # e.g. "Fri 18 Dec"
ABOUT_PEOPLE = _flag("ABOUT_PEOPLE")
# The live checkout (checked 21 Oct 2026) only returns shipping rates for Norway. Keep off until zones are fixed.
INTERNATIONAL = _flag("INTERNATIONAL")
# Review copy (set by preview.py): preview notes on forms; "Go to checkout" opens the animated demo checkout.
PREVIEW = _flag("PREVIEW")
DEMO_CHECKOUT = _flag("DEMO_CHECKOUT", "1" if PREVIEW else "0")

if TODAY > datetime.date(2027, 11, 30):
    print("WARNING: the delivery-estimate holiday list (src/js/00-core.js) ends in 2027; extend it.")

# Passed to the front end as window.CTS_CFG
JS_CFG = {"qa": int(QUICK_ADD), "pqa": int(PHONE_QUICK_ADD), "gift": int(GIFT_NOTE), "season": SEASON,
          "demo": int(DEMO_CHECKOUT), "preview": int(PREVIEW), "shop": SHOP_URL, "email": EMAIL}
