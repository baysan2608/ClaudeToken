// 20-cart: CTS.cart (lines in localStorage 'cts-cart' through CTS.store), the cart drawer (§2.5, F12), "goes well with",
// and the added-to-cart butterfly flight CTS.flight (§6). Owner: WP3 cart. Markup and the line/pick templates: cts/cart.py.
const C = window.CTS, { $, $$, esc, money, url, store } = C, D = document, K = 'cts-cart';
const dlg = $('#cart'), list = $('#cart-lines'), co = $('#checkout'), conf = $('#cart-added'), recBox = $('#cart-recs');
const COL = JSON.parse(dlg.dataset.colours), onCo = $('#co'), gift = $('#cart-note');
const ok = x => x && x.id && x.q > 0;
const load = () => [].concat(store.get(K, []) || []).filter(ok);
const uniq = a => [...new Set(a)].filter(Boolean);
const byLi = el => items.find(y => y.id + '' == el.closest('li').dataset.id);
// <script type="text/x-tpl"> blocks from cts/cart.py; {key} placeholders take values that are already escaped
const tpl = (id, o) => $('#' + id).textContent.replace(/\{(\w+)\}/g, (_, k) => o[k]);
let items = load(), last, ct, rows = [];

const count = () => items.reduce((a, x) => a + x.q, 0);
// the gift note (GIFT_NOTE builds only) is read from the textarea itself, so a value the browser restores still counts
const href = () => {
  const n = gift && gift.value.trim();
  return C.cfg.demo ? url('/checkout/') : C.cfg.shop + (items[0] ? '/cart/' + items.map(x => x.id + ':' + x.q).join(',')
    + (n ? '?note=' + encodeURIComponent(n) : '') : '/cart');
};
const badge = pop => {
  const n = count();
  $$('[data-cart-count]').forEach(b => {
    b.textContent = n || '';
    if (pop && !C.reduced()) b.animate({ transform: ['none', 'scale(1.12)', 'none'] }, 200);   // 1 -> 1.12 -> 1
  });
  $$('.hdr__cart').forEach(a => a.setAttribute('aria-label', n ? `Cart, ${n} piece${n > 1 ? 's' : ''}` : 'Cart'));
};

// one line (§2.5 table): image, name, colour + size selects built from vs, stepper, Remove, line total
const opts = (vals, cur) => vals.map(v => `<option${v == cur ? ' selected' : ''}>${esc(v)}</option>`).join('');
const sel = (k, x, vals, cur, pre = '') => (vals[1] ? tpl('cart-ts', { pre, k, l: k == 'c' ? 'Colour' : 'Size', t: esc(x.t), o: opts(vals, cur) })
  : cur ? `<span class="cart-val">${pre}${esc(cur)}</span>` : '');
const line = x => {
  const vs = x.vs || [];
  return tpl('cart-tl', { id: esc(x.id), i: esc(url(x.i)), u: esc(url(x.u)), t: esc(x.t), lt: money(x.p * x.q), q: x.q,
    each: x.q > 1 ? `<p class="small num">${x.q} × ${money(x.p)}</p>` : '', dis: x.q < 2 ? ' disabled' : '',
    o: sel('c', x, uniq(vs.map(v => v[1])), x.c, COL[x.c] ? `<i style="background:${COL[x.c]}"></i>` : '')
      + sel('s', x, uniq(vs.filter(v => v[1] == x.c).map(v => v[2])), x.s) });
};
const hush = () => { clearTimeout(ct); conf.className = 'cart-added'; conf.lastChild.textContent = ''; };
const render = quiet => {
  if (!quiet) badge();
  const has = !!items[0];
  $('#cart-empty').hidden = has;
  $('#cart-sum').hidden = list.hidden = !has;
  list.innerHTML = items.map(line).join('');
  $('#cart-total').textContent = money(items.reduce((a, x) => a + x.p * x.q, 0));
  co.href = href();
  if (!has) { recBox.hidden = true; hush(); if (C.dialog.isOpen(dlg)) recent(); }
};
// read = 1 takes the stored cart instead of writing it (another tab changed it, or the page came back from the bfcache)
const save = (quiet, read) => { if (read) items = load(); else store.set(K, items); C.emit('cart', C.cart.items()); render(quiet); };
addEventListener('storage', e => { if (e.key == K) save(0, 1); });
addEventListener('pageshow', e => { if (e.persisted) save(0, 1); });
const refocus = (id, s) => {
  const li = $$('li', list).find(l => l.dataset.id == id + '');
  (li && $(s, li) || $('[data-dlg-close]', dlg)).focus();
};

// empty state: recently viewed (WP1) when it exists
const recent = () => {
  const w = $('#cart-rvw');
  if (C.recent && !onCo) C.recent.render($('#cart-rv'), { max: 6, title: '' }).then(n => { w.hidden = !n; });
};

// "goes well with" (§2.5): same line, other style groups first (for a top: leggings & briefs, then cardigans); then the same
// fibre in a complementary group; then a complementary group in any fibre. Never the group just added, never a fallback list.
const kind = g => (/^(cami|tank|short|long|body)/.test(g) ? 'T' : /^(neck|brac|earr|rings)/.test(g) ? 'J' : g);
const COMP = { T: ['leggings-briefs', 'cardigans-boleros', 'T'], 'leggings-briefs': ['T', 'cardigans-boleros'],
  'cardigans-boleros': ['T', 'leggings-briefs'], J: ['J'], null: ['J'] };
const rank = (g, m) => { const i = g && g != m ? (COMP[kind(m)] || []).indexOf(kind(g)) : -1; return i < 0 ? 9 : i; };
const recs = async () => {
  if (!items[0] || onCo) return;
  rows = (await C.index()) || [];
  if (!items[0]) return;
  // the line just added, as it is in the cart now (its colour or size may have been changed), else the newest line
  const L = items.find(x => x.h == (last || {}).h) || items[items.length - 1], f = h => rows.find(r => r.h == h) || {}, me = f(L.h);
  const groups = items.map(x => f(x.h).g), size = L.s || (items.find(x => x.s) || {}).s;
  // tiers: same line 0+, same fibre 10+, any fibre 20+; a group already in the cart sorts later within its tier
  const score = r => {
    const k = rank(r.g, me.g);
    return k > 8 ? 99 : k + 5 * groups.includes(r.g) + (me.l && r.l == me.l ? 0 : k > 1 ? 99 : r.w && r.w == me.w ? 10 : 20);
  };
  const pool = me.h ? rows.filter(r => r.v && r.v[0] && !items.some(x => x.h == r.h)).map(r => [score(r), r])
    .filter(x => x[0] < 99).sort((a, b) => a[0] - b[0]).map(x => x[1]) : [];
  const picks = [];
  pool.forEach(r => { if (!picks[2] && !picks.some(p => p.g == r.g)) picks.push(r); });   // three different groups first
  pool.forEach(r => { if (!picks[2] && !picks.includes(r)) picks.push(r); });
  recBox.hidden = !picks[0];
  $('ul', recBox).innerHTML = picks.map(r => {
    const cs = uniq(r.v.map(v => v[1])), c = cs.includes(L.c) ? L.c : cs[0] || '', ss = uniq(r.v.filter(v => v[1] == c).map(v => v[2]));
    const s = ss.includes(size) ? size : '';
    return tpl('cart-tr', { h: esc(r.h), c: esc(c), u: esc(url(r.u)), i: esc(url(r.i)), n: esc(r.n), m: esc([c, money(r.p)].filter(Boolean).join(' · ')),
      s: ss[1] ? tpl('cart-ts', { pre: '', k: '', l: 'Size', t: esc(r.n), o: (s ? '' : '<option value="">Size</option>') + opts(ss, s) }) : '',
      b: ss[1] ? s ? 'Add in ' + s : 'Choose size' : 'Add' });
  }).join('');
};
recBox.addEventListener('change', e => {
  const v = e.target.value;
  $('[data-add]', e.target.closest('li')).textContent = v ? 'Add in ' + v : 'Choose size';
});
recBox.addEventListener('click', e => {
  const b = e.target.closest('[data-add]');
  if (!b) return;
  const li = b.closest('li'), r = rows.find(x => x.h == li.dataset.h), s = $('select', li), z = s && s.value;
  if (s && !z) return s.focus();
  const v = r.v.find(x => x[1] == li.dataset.c && (!s || x[2] == z)) || r.v[0];
  add({ id: v[0], h: r.h, t: r.n, c: v[1], s: v[2], p: v[3], i: r.i, u: r.u, vs: r.v }, { from: b })
    .then(() => refocus(v[0], 'a'));
});

// line edits: colour/size swap the id in place (merging duplicates), stepper, Remove; focus stays on the same control
list.addEventListener('change', e => {
  const s = e.target, k = s.dataset.k, x = byLi(s), c = k == 'c' ? s.value : x.c, z = k == 's' ? s.value : x.s;
  const v = x.vs.find(w => w[1] == c && w[2] == z) || x.vs.find(w => w[1] == c);
  let t = items.find(y => y != x && y.id == v[0]);
  if (t) { t.q += x.q; items.splice(items.indexOf(x), 1); } else t = Object.assign(x, { id: v[0], c: v[1], s: v[2], p: v[3] });
  save();
  refocus(t.id, `[data-k=${k}]`);   // the select itself announces its new value
});
// stepper (never below 1) and Remove (q 0); focus stays on the stepper, or moves to the next line's Remove
list.addEventListener('click', e => {
  const b = e.target.closest('[data-d],[data-rm]'), x = b && byLi(b), i = items.indexOf(x), d = b && +b.dataset.d;
  if (!x) return;
  x.q = d ? Math.max(1, x.q + d) : 0;
  items = items.filter(ok);
  save();
  refocus((x.q ? x : items[i] || items[i - 1] || {}).id, d ? `[data-d="${x.q < 2 ? 1 : d}"]` : '[data-rm]');
  C.live(x.q ? `Quantity ${x.q} · ${money(x.p * x.q)}` : x.t + ' removed');
});

// CTS.flight(fromEl): one 16px brown butterfly along a quadratic arc to the visible header cart icon, two wing beats, 700ms
const flight = from => new Promise(res => {
  const t = $((D.documentElement.classList.contains('cbar-on') ? '.cbar' : '.hdr') + ' .hdr__cart'), a = from && from.getBoundingClientRect();
  if (C.reduced() || !t || !a || !a.width || !D.body.animate) return res();
  D.body.insertAdjacentHTML('beforeend', '<svg class="bf bf-flight" aria-hidden="true"><use href="#bf"/></svg>');
  const el = D.body.lastElementChild, k = [], mid = r => [r.left + r.width / 2 - 8, r.top + r.height / 2 - 8];
  // a quadratic arc lifting up to 120px above the higher end (but staying on screen); scaleX 1 -> .7 -> 1 twice; fade at the end
  const [x0, y0] = mid(a), [x2, y2] = mid(t.getBoundingClientRect()), x1 = (x0 + x2) / 2, y1 = Math.max(4, Math.min(y0, y2) - 120);
  for (let i = 0; i <= 20; i++) {
    const p = i / 20, q = 1 - p, f = (u, v, w) => q * q * u + 2 * q * p * v + p * p * w;
    k.push({ transform: `translate(${f(x0, x1, x2)}px,${f(y0, y1, y2)}px) scaleX(${0.85 + 0.15 * Math.cos(4 * Math.PI * p)})`, opacity: Math.min(1, q / 0.15) });
  }
  const end = () => { if (el.isConnected) { el.remove(); res(); } };
  el.animate(k, { duration: 700, easing: 'cubic-bezier(.25,.1,.25,1)' }).onfinish = end;
  setTimeout(end, 1200);
});

// reduced motion: the static butterfly in #cart-added shows for 1.5s (CSS shows it only under prefers-reduced-motion)
const confirm = msg => {
  hush();
  conf.className = 'cart-added on bf-on';
  conf.lastChild.textContent = msg;
  setTimeout(() => conf.classList.remove('bf-on'), 1500);
  ct = setTimeout(hush, 4000);
};
const open = opener => {
  render();
  C.dialog.open(dlg, opener);
  if (items[0]) recs(); else recent();
};
// add(lines, {from}): merge by id, save, emit, fly, pop the badge, open the drawer with "Emily camisole · Ivory · M — added"
const add = (lines, o = {}) => {
  lines = [].concat(lines || []).filter(x => x && x.id);
  if (!lines[0]) return Promise.resolve();
  lines.forEach(l => {
    const f = items.find(x => x.id == l.id);
    if (f) f.q += l.q || 1; else items.push({ ...l, q: l.q || 1 });
  });
  last = lines[lines.length - 1];
  save(1);
  const from = o.from, inside = dlg.contains(from || null);
  const msg = (lines[1] ? lines.length + ' pieces' : [last.t, last.c, last.s].filter(Boolean).join(' · ')) + ' — added';
  return (inside ? Promise.resolve() : flight(from)).then(() => new Promise(res => {
    badge(1);
    setTimeout(() => {
      if (inside) recs(); else open(from);
      setTimeout(() => { confirm(msg); res(); }, 60);
    }, C.reduced() || inside ? 0 : 200);
  }));
};
C.flight = flight;
C.cart = { items: () => items.map(x => ({ ...x })), add, set: a => { items = [].concat(a || []).filter(ok).map(x => ({ ...x })); save(); },
  count, open, checkoutHref: href };

// header cart links open the drawer; in a preview without the demo checkout, the checkout button says it is off
D.addEventListener('click', e => {
  const a = e.target.closest('[data-open-cart]');
  if (a) { e.preventDefault(); if (!C.dialog.isOpen(dlg)) open(a); }
});
co.addEventListener('click', e => {
  const off = $('#cart-off');
  if (off) { e.preventDefault(); off.textContent = 'Checkout is turned off in this preview.'; }
});
if (gift) gift.addEventListener('input', () => { co.href = href(); });
C.on('dialog', d => { if (d.el == dlg && !d.open) hush(); });
render();
