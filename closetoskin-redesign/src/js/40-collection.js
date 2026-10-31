// 40-collection: filters, sort, live counts, hash state, show all, empty state, filter sheet, popovers, scroll restore,
// back to top, and the gifts controls (§3.2, §3.4, F7, F8). Owner: WP2 collections.
// Hash #f8515-y<style>-cblack-sasc-all (gifts #u500-jewellery). A filter key is the card attribute it reads:
// w (fibre, token f), y (style), c (colours), b and t (gifts budget and type, no token prefix).
// Every [data-v] button is a filter value (data-k names its key; the cart drawer's own [data-k] selects have no data-v):
// toolbar and sheet chips toggle it; .col-x buttons (active chips, empty-state "Remove") show only while it is active.
const C = window.CTS, { $, $$ } = C, D = document, G = $('#col-grid'), U = $('.col-top'), on = (t, f, x = window) => x.addEventListener(t, f);
if (U) {
  const f = () => { U.hidden = scrollY < 2 * innerHeight; };
  on('scroll', f);
  f();
  U.onclick = () => { scrollTo(0, 0); $('h1').focus(); };   // the h1 has tabindex=-1
}
if (G) {
  const cards = $$('.card', G), ed = $('[data-ed]', G), ctl = $$('[data-v]'), bar = $('#col-bar'), sheet = $('#col-sheet'),
    more = $('#col-all'), N = $('[data-nf]'), K = 'cts-scroll:' + location.pathname, F = [...'wycbt'], T = { all: ['all', 1] },
    pre = k => 'bt'.includes(k) ? '' : k == 'w' ? 'f' : k,
    // close an open colour/style popover unless t is inside it; its summary takes focus back when f was inside it
    shut = (t, f) => $$('.col-pop[open]').forEach(p => { if (!t || !p.contains(t)) { p.open = 0; p.contains(f) && p.firstChild.focus(); } });
  ctl.forEach(b => { const { k, v } = b.dataset; if (v) T[pre(k) + v] = [k, v]; });
  'asc desc wool'.split(' ').map(v => T['s' + v] = ['s', v]);
  let st = {}, L = [], cap = 0;
  // read the hash, then render. A token is known when it sits between "-" (style slugs contain "-" themselves)
  const read = () => {
    const h = '-' + decodeURIComponent(location.hash.slice(1)) + '-', s = {};
    let k = h == '--';
    for (const x in T) if (h.includes('-' + x + '-')) k = s[T[x][0]] = T[x][1];
    if (k) st = s;   // a foreign hash (the skip link's #main) keeps the filters
    render();
  };
  const ok = s => c => F.every(k => !s[k] || c.dataset[k].split(' ').includes(s[k]));
  const cnt = s => cards.filter(ok(s)).length;
  const cmp = ({ dataset: a }, { dataset: b }) => ({ asc: a.p - b.p, desc: b.p - a.p, wool: b.wool - a.wool || a.p - b.p }[st.s] || a.i - b.i);
  const render = () => {
    const f = F.filter(k => st[k]), n = (L = cards.filter(ok(st)).sort(cmp)).length, nf = f.length + !!st.s;
    cap = st.all ? 1e9 : ed && !f[0] ? 23 : 24;
    cards.forEach(c => c.hidden = 1);
    L.forEach((c, i) => { c.hidden = 0; c.classList.toggle('is-more', i >= cap); G.append(c); });
    if (ed) { ed.hidden = f[0]; G.insertBefore(ed, L[6] || null); }
    ctl.forEach(b => {
      const { k, v } = b.dataset, p = (st[k] || '') == v, x = cnt({ ...st, [k]: v }), s = $('.n', b), r = $('.r', b);
      if ('x' in b.dataset) b.hidden = !p; else b.ariaPressed = p;
      b.ariaDisabled = !x && !p;
      if (s) s.textContent = x;
      if (r) r.textContent = cnt({ ...st, [k]: '' });
    });
    $$('.col-sort').forEach(s => s.value = st.s || '');
    $$('[data-cn]').forEach(x => x.textContent = n + ' piece' + (n == 1 ? '' : 's'));
    if (N) N.textContent = nf ? `(${nf})` : '';
    if (more) { more.parentNode.hidden = n <= cap; more.textContent = 'Show all ' + n; }
    $('#col-empty').hidden = n;
    const h = [...f, 's'].filter(k => st[k]).map(k => pre(k) + st[k]).concat(st.all ? 'all' : []).join('-');
    if (h != location.hash.slice(1)) history.replaceState(null, '', h ? '#' + h : location.pathname);
  };
  // a change made below the fold brings the first results back under the sticky toolbar (instantly, like the cards: §6)
  const go = (s, u) => {
    st = s;
    render();
    const r = u && !C.dialog.top() && G.getBoundingClientRect().top - bar.getBoundingClientRect().bottom;
    if (r < 0) scrollBy(0, r);
  };
  on('click', e => {
    const t = e.target, b = t.closest('[data-v]'), z = b || t.closest('[data-clear]'), o = t.closest('.col-bar__open');
    if (z) {
      const { k, v } = z.dataset;
      if (!b) go({ s: st.s }, 1);
      else if (b.ariaDisabled != 'true') go({ ...st, [k]: st[k] == v ? '' : v, all: 0 }, 1);
      // a Remove / Clear all button that hid itself: keep keyboard focus in the toolbar
      if (!z.getClientRects().length) C.focusables(bar)[0].focus();
    } else if (t.closest('#col-all')) { const c = L[cap]; go({ ...st, all: 1 }); $('a', c).focus(); }
    else if (o) C.dialog.open(sheet, o);
    shut(!b && t, b);
  }, D);
  on('keydown', e => { if (e.key == 'Escape') shut(0, D.activeElement); }, D);
  on('change', e => { if (e.target.matches('.col-sort')) go({ ...st, s: e.target.value }, 1); }, D);
  C.on('dialog', e => { if (e.el == sheet && !e.open) go(st, 1); });
  read();
  // Back or reload: the hash brings the filters back (here, and on a bfcache pageshow) and the scroll position comes from
  // sessionStorage. Manual restoration keeps the browser from scrolling before the scripts run (10-shell.js throws when a
  // desktop page starts below 160px, which would stop this file).
  history.scrollRestoration = 'manual';
  if (/k|lo/.test(performance.getEntriesByType('navigation').map(e => e.type))) scrollTo(0, C.session.get(K, 0));
  on('pagehide', () => C.session.set(K, scrollY));
  on('pageshow', read);
  on('hashchange', read);
}
