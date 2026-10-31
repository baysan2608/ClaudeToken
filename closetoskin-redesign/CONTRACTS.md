# v4 build contracts

How the generator is split, who owns what, and the shared APIs. The design and copy source of truth is the
v4 spec (`$S/v4/spec.md`, where `$S=/tmp/claude-0/-home-user-ClaudeToken/7806656f-c485-5c9c-bd22-ea313e4247ff/scratchpad`).
Section numbers below (§, F) refer to it. The v3 sources are kept for reference in `$S/v3src/` (build.py, app.js, styles.css, art.py, preview.py).

## Layout and ownership

| Path | Owner | What |
|---|---|---|
| `build.py` | foundation | orchestrator: load catalogue, assets, call each module's `build(products, best)`, sitemap |
| `cts/config.py` | foundation | flags (SEASON, QUICK_ADD, GIFT_NOTE, PAYMENT_NOTE, PREVIEW, DEMO_CHECKOUT …), paths, contact facts |
| `cts/data.py` | foundation | catalogue, naming, fibres, tiers, size chart, copy constants, policy wording |
| `cts/shell.py` | foundation | `page()`, header/compact bar/mega/phone menu, footer, logo, butterfly, icons, `card()`, `crumbs()`, `accordion()`, `copy_email()` |
| `cts/imagery.py` | WP6 imagery | `ART`, `art()`, `art_preload()`, `bars()`, `frame_cls()` |
| `cts/assets.py` | foundation | CSS/JS bundles, fonts, images, favicon, redirects, robots, sitemap, search-index.json (calls `search.index`) |
| `cts/product.py` + `src/css/50-product.css` + `src/js/50-product.js` + `src/js/55-recent.js` | WP1 product | all 107 PDPs (§3.3, F3, F4, F10, F14, F15) |
| `cts/collections.py` + `src/css/40-collection.css` + `src/css/45-quickadd.css` + `src/js/40-collection.js` + `src/js/45-quickadd.js` | WP2 collections | every `/collections/…` page incl. gifts, fibre and line pages (§3.2, §3.4, F7, F8, F16, F19) |
| `cts/cart.py` + `cts/checkout.py` + `src/css/60-cart.css` + `src/css/90-demo-checkout.css` + `src/js/20-cart.js` + `src/js/90-demo-checkout.js` | WP3 cart | cart drawer, butterfly flight, demo checkout `/checkout/` (§2.5, F12, §6) |
| `cts/search.py` + `cts/size.py` + `src/css/70-search.css` + `src/css/75-size.css` + `src/js/30-search.js` + `src/js/35-size.js` | WP4 search & size | search overlay, `/search/`, index, find-my-size sheet (§2.6, §2.7, F5, F9) |
| `cts/home.py` + `cts/pages.py` + `src/css/30-home.css` + `src/css/80-pages.css` + `src/js/60-home.js` | WP5 home & pages | home, finder, taupe band, guide, about, delivery & returns, contact, terms, 404 (§3.1, §3.5–3.8, F11) |
| `art.py` + `preview.py` + `cts/imagery.py` + `src/img/` | WP6 imagery | art-directed crops, catalogue pass in the preview, production crop classes, preview banner (§5, F13) |

**Never edit a file you do not own.** Foundation files are frozen during the build. If a foundation helper is wrong or missing,
work around it inside your own files and say so in your report; don't patch shared files. Keep every Python module importable and
every JS file syntactically valid at all times (write whole files), because six packages build at once.

Files whose name contains `demo` are bundled only when `DEMO_CHECKOUT=1` (the review copy). CSS and JS files are concatenated
in file-name order; each JS file runs in its own scope (wrapped in an IIFE) and shares state only through `window.CTS`.

## Python API (import from `cts`)

`config`: `ROOT, DIST, SITE_URL, SHOP_URL, NOINDEX, PREVIEW, DEMO_CHECKOUT, SEASON, QUICK_ADD, PHONE_QUICK_ADD, GIFT_NOTE,
PAYMENT_NOTE, XMAS_LAST_ORDER, ABOUT_PEOPLE, INTERNATIONAL, EMAIL, HOURS, ADDRESS, INSTAGRAM, FACEBOOK, TODAY`.

`data.load_catalog() -> (products, best)`. Product dict:

| key | meaning |
|---|---|
| `i` | catalogue order (featured order) |
| `handle`, `url` | `/products/<handle>/` |
| `code` | the store's raw title (style code, searchable: "Emily_SS", "909 04 ML", "1S051") |
| `name` | unique internal name (jewellery: "Bracelet by Maria Calderara 1S051") — use for LD and uniqueness |
| `display` | what shoppers read: "Emily camisole", "909 silk long-sleeve top", "Woven leather hobo", "Bracelet by Maria Calderara", "Earrings" |
| `cat` | `underwear` · `handbags` · `accessories` (jewellery) |
| `group` | underwear: style slug (`camisoles` …); jewellery: `necklaces/bracelets/earrings/rings`; bags: None |
| `style` | underwear garment key ("Camisole", "Long-Sleeve Turtleneck" …) → `GARMENT_COPY`, `SHORT_STYLE` |
| `line` (= `model`) | underwear line: "Emily", "Amélie", "909" … |
| `tier` | jewellery tier `A/B/C` (Venice only on A) |
| `fibre` | `8515` · `7030` · `cws` · `silk` (underwear only) → `FIBRES[fibre]` |
| `wool` | wool % (int) |
| `comp` | "85% wool · 15% silk" |
| `warmth` | light · medium · warm · warmest (always labelled "by wool content") |
| `facts` | her cleaned description lines (bags/jewellery; jewellery facts already exclude the tier sentence) |
| `colours`, `sizes` | display labels (Ivony→Ivory, Small→S) |
| `variants` | `[{id, colour, size, price, available}]` |
| `price` | min price · `images` `[{src, v, w, h}]` (Shopify CDN) · `best` bool |

Also: `data.lines(products)` (15 lines with ≥2 pieces), `line_slug(line)` → `ilary-line`, `card_meta(p)`, `alt_text(p)`,
`UNDERWEAR_STYLES` (slug → singular, title, h1, intro), `STYLE_SHORT`, `JEWELLERY_TYPES`, `FIBRES`, `FIBRE_ORDER`, `WARMTH`,
`GARMENT_COPY`, `SHORT_STYLE`, `PLURAL_GARMENTS`, `TIER_SENTENCE`, `COLOURS`, `SIZE_COLS`, `SIZE_CHART_FULL`, `COLLECTION_COPY`,
`HOME_TITLE`, `HOME_META`, `HANDBAGS_META`, `SHIP_META`, `DELIVERY_FACT_NOJS`, `RETURN_FACT_UNDERWEAR`, `RETURN_FACT_OTHER`,
`POLICY_DELIVERY`, `POLICY_RETURNS_UNDERWEAR`, `POLICY_RETURNS_OTHER`, `POLICY_ABROAD`.

`shell`: `page(path, title, desc, body, active="", ld=(), og_image=None, preload=None, size=False, index=True, cls="")`
(set `size=True` on pages that need the find-my-size sheet: underwear PDPs, underwear collections, home, guide; **never** on bags or
jewellery pages; `index=False` for /search/ and /checkout/), `card(p, eager=False, pos=None, sizes=…)`, `grid(html)`,
`crumbs([(name, url|None)…]) -> (html, ld)`, `accordion(title, body_html, open_=False, id_="")`, `copy_email(cls="")`, `bf(cls)`,
`logo(light)`, `picture(im, alt, sizes, widths, eager, cls)`, `img_url(im, w)`, `money(n)`, `cart_base(p)`, `colour_slug(c)`,
`ICONS[name]` (search bag menu close plus minus chevron back copy check), `ORG_LD`, `SHIP_LD`, `e()` (HTML escape).

`imagery`: `art(name, alt, sizes, eager=False, cls="")`, `art_preload(name, sizes)`, names in `ART` (hero-desktop, hero-phone,
tile-camisoles, tile-tank-tops, tile-short-sleeve, tile-long-sleeve, tile-bodysuits, tile-cardigans, tile-leggings, story-knit,
story-lace-40, story-weave, bags-feature, jewel-lead, jewel-pearls, jewel-pendant, about-hands).

## HTML conventions

- Write headings in lowercase **in the source**; CSS never lowercases headings, because proper nouns keep capitals
  ("the Ilary line", "Ilary turtleneck", "Maria Calderara", "Norway").
- Classes are prefixed per package: `pdp-`, `col-`, `qa-`, `cart-`, `co-` (checkout), `srch-`, `size-`, `home-`, `pg-`.
- Reuse foundation classes: `.wrap .narrow .sec .sec--first .sec__head .center .prose .long .display .statement .label .small
  .micro .ink .num .btn .btn--outline .btn--taupe .btn--stone .btn--block .btn-text .icon-btn .chip .chips input.vh .field .input
  .tbl .tbl-wrap .acc .frame .band--taupe .band--card .bf .bf--mark .bf--wm .wm .copy .copy-btn .grid .card`.
- Square chip with a hidden radio: `<input class="vh" type="radio" name="size" id="s-M" value="M"><label class="chip" for="s-M">M</label>`.
- Delivery estimate: `<span data-eta>2–5 days with Posten</span>`; core JS replaces the text with e.g. "Wed 4 – Mon 9 Nov".
- Dialogs: `<div class="dlg dlg--right|dlg--left|dlg--sheet|dlg--top" id="…" role="dialog" aria-modal="true" aria-labelledby="…" hidden>`
  with `.dlg__head` (h2 + `<button class="icon-btn" data-dlg-close aria-label="Close …">`), `.dlg__body`, optional `.dlg__foot`.
  `dlg--sheet` = bottom sheet on phone, right drawer on desktop. Open with `CTS.dialog.open(el, opener)`. One `.scrim` exists per page.
- Butterfly: only the uses in §1.6. `bf("bf bf--wm")` inside a `.wm` container for watermarks.
- Prices: `money()` → "NOK 1,940". Tabular numerals (`.num`).

## Front-end API: `window.CTS`

Foundation (`src/js/00-core.js`, `10-shell.js`): `$ $$ esc money cfg ROOT PREVIEW url(u) store session on(name,fn) emit(name,detail)
reduced() fine() index() live(msg) eta(now) dialog{open,close,top,isOpen} copy(text,btn) focusables(el)`.
- `cfg` = `{qa, pqa, gift, season, demo, preview, shop, email}`.
- `url(u)` makes root-relative paths work in the preview (sub-path). **Every URL built in JS must go through `CTS.url()`**, including image
  paths from JSON (`CTS.url(item.i)`).
- `store`/`session`: `get(key, default)`, `set(key, value)` (JSON, try/catch, in-memory fallback). Keys: `cts-cart`, `cts-seen`, `cts-scroll:<path>`.
- `index()` → Promise of the search index array (cached).
- Events (`on/emit`): `cart` (detail: items array, after every change), `dialog` ({el, open}), `size` ({size} when a size is picked anywhere).
- Search forms: any `<form data-search-form>` with an `input[type=search]` goes to `/search/#q-<term>` (spaces → `-`, `encodeURIComponent`).
- Links/buttons with `data-open-size` open the size sheet when the page has one.
- `[data-copy="text"]` buttons copy and flip to "Copied" (or `data-done`).

Provided by packages (other packages may call these; check existence first, e.g. `C.cart && C.cart.add(...)`):
- **WP3** `CTS.cart = {items(), add(lines, {from}), set(items), count(), open(opener), checkoutHref()}` and `CTS.flight(fromEl) -> Promise`.
  A line is `{id, q, h, t, c, s, p, i, u, vs}` (variant id, qty, handle, display title, colour, size, unit price, image, product url,
  variant matrix `[[id, colour, size, price, available]]`). `add()` merges by id, saves to `cts-cart`, emits `cart`, plays the
  butterfly flight from `from`, pops the badge, opens the drawer with the confirmation line "Emily camisole · Ivory · M — added".
  The header link `[data-open-cart]` opens the drawer.
- **WP4** `CTS.size = {available(), open({opener, onUse(size)})}`; `onUse` receives "S"|"M"|"L". When no `onUse` is given, the sheet
  checks the matching `input[name=size][value=X]` in the page's main buy form (`#atc-form`) or finder (`[data-size-target]`), then
  scrolls to it and focuses it. It also emits `size`.
- **WP1** `CTS.recent = {push(handle), list(), render(container, {exclude, max, title})}` (hidden when empty; uses `CTS.index()`).
- Card data for quick add / recommendations: every `.card` has `data-item` = `cart_base(p)` JSON plus `data-h data-w data-y data-cat
  data-c data-p data-wool data-i`.

## Search index (`dist/search-index.json`, written from `search.index()`)

Array of objects. Products: `{n: display, u: url, i: image(120w), p: price, m: meta (comp / "Woven leather · made in Italy" / code),
b: bestseller bool, h: handle, l: line, g: group, w: fibre key, wool: %, cat, t: tier, v: [[id, colour, size, price]] (underwear),
k: keywords}`. Collections/pages: `{type: "c", n, u, k, count}`. WP3 and WP1 rely on `h, l, g, w, wool, cat, n, u, i, p, m, v`.

## Hashes (state that survives Back and the preview)

- Collections: `#f8515-y<style>-cblack-sasc-all` (tokens `f<fibre> y<style> c<colour> s<asc|desc|wool> all`, joined with `-`).
- Gifts: as spec §3.4 (`#b<budget>-t<type>` style tokens).
- Search: `#q-<term>`.
- Fibre filter link format used by the finder: `/collections/long-sleeve-tops/#f8515`.

## Build and test without colliding

Each package builds into its own folder and serves it on its own port:

    cd /home/user/ClaudeToken/closetoskin-redesign
    DIST=/tmp/cts-wpN/dist python3 build.py
    python3 -m http.server 88N0 -d /tmp/cts-wpN/dist   # run in the background

Playwright: `require('/opt/node-tools/node_modules/playwright')`, `chromium.launch({executablePath:'/opt/pw-browsers/chromium'})`.
Test at 390×844 (isMobile, hasTouch, DPR 2) and 1440×900. Check the console for errors. The audit scripts in `$S/wf/ux-audit/`
(`atc.js back.js pages.js geo.js jimg.js j3.js j4.js blank.js`) can be adapted. The review copy is `python3 preview.py <outdir> v4`
(WP6 owns it); it inlines CSS/JS/fonts and rewrites links to relative paths, so test anything URL-related there too.

Do not fetch closetoskin.com pages (they sit behind a bot check, which must not be bypassed). The catalogue snapshot in
`data/catalog.json` and images on `cdn.shopify.com` are fine.

## Budgets (production, minified)

CSS: foundation ≈19.7 KB; each package ≤4 KB (demo checkout excluded). JS: foundation ≈7.5 KB; each package ≤4 KB (cart ≤5 KB;
demo checkout excluded). Fonts and images: spec §7.
