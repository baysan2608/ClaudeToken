// 40-collection: filters, sort, live counts, hash state, show all, empty state, filter sheet, popovers, scroll restore,
// back to top, and the gifts controls (§3.2, §3.4, F7, F8). Owner: WP2 collections.
// Hash #f8515-y<style>-cblack-sasc-all (gifts #u500-jewellery). Cards carry data-w y c p wool i (gifts also data-b t).
// Every [data-k][data-v] button is a filter value: toolbar and sheet chips toggle it; .col-x buttons (active chips,
// empty-state "Remove") show only while their value is active.
const C = window.CTS, { $, $$ } = C, D = document, G = $('#col-grid'), U = $('.col-top');
const sm = () => ({ behavior: C.reduced() ? 'auto' : 'smooth' });
if (U) {
  const f = () => { U.hidden = scrollY < 2 * innerHeight; };
  addEventListener('scroll', f);
  f();
  U.onclick = () => { scrollTo({ top: 0, ...sm() }); const h = $('h1'); h.tabIndex = -1; h.focus({ preventScroll: true }); };
}
if (G) {
  const cards = $$('.card', G), ed = $('[data-ed]', G), ctl = $$('[data-k]'), bar = $('#col-bar'), act = $('#col-act'), sheet = $('#col-sheet'),
    K = 'cts-scroll:' + location.pathname, A = { f: 'w', y: 'y', c: 'c', b: 'b', t: 't' }, T = new Map([['all', ['all', 1]]]);
  const pre = k => ('fycs'.includes(k) ? k : '');     // gifts tokens (b, t) carry no prefix
  ctl.forEach(b => { const { k, v } = b.dataset; if (v) T.set(pre(k) + v, [k, v]); });
  $$('#sort option').forEach(o => { if (o.value) T.set('s' + o.value, ['s', o.value]); });
  let st = {}, L = [], cap = 0;
  // style slugs contain "-", so take the longest known token at each step
  const read = () => {
    st = {};
    const p = decodeURIComponent(location.hash.slice(1)).split('-');
    for (let i = 0, j, t; i < p.length; i++) for (j = p.length; j > i; j--) if ((t = T.get(p.slice(i, j).join('-')))) { st[t[0]] = t[1]; i = j - 1; break; }
  };
  const ok = s => c => Object.keys(A).every(k => !s[k] || (' ' + c.dataset[A[k]] + ' ').includes(' ' + s[k] + ' '));
  const cnt = s => cards.filter(ok(s)).length;
  const d = (c, k) => +c.dataset[k];
  const cmp = (a, b) => ({ asc: d(a, 'p') - d(b, 'p'), desc: d(b, 'p') - d(a, 'p'), wool: d(b, 'wool') - d(a, 'wool') || d(a, 'p') - d(b, 'p') }[st.s] || d(a, 'i') - d(b, 'i'));
  const render = () => {
    const on = Object.keys(A).filter(k => st[k]), n = (L = cards.filter(ok(st)).sort(cmp)).length, nf = on.length + !!st.s, m = $('#col-all');
    cap = st.all ? 1e9 : ed && !on[0] ? 23 : 24;
    cards.forEach(c => { c.hidden = 1; });
    L.forEach((c, i) => { c.hidden = 0; c.classList.toggle('is-more', i >= cap); G.append(c); });
    if (ed) { ed.hidden = !!on[0]; G.insertBefore(ed, L[6] || null); }
    ctl.forEach(b => {
      const { k, v } = b.dataset, p = (st[k] || '') == v, x = cnt({ ...st, [k]: v }), s = $('.n', b), r = $('.r', b);
      if (b.matches('.col-x')) b.hidden = !p; else b.ariaPressed = p;
      b.ariaDisabled = !x && !p;
      if (s) s.textContent = `(${x})`;
      if (r) r.textContent = `(${cnt({ ...st, [k]: '' })})`;
    });
    $$('.col-sort').forEach(s => { s.value = st.s || ''; });
    $$('[data-n]').forEach(x => { x.textContent = n + (n == 1 ? ' piece' : ' pieces'); });
    $$('[data-nf]').forEach(x => { x.textContent = nf ? ` (${nf})` : ''; });
    if (m) { m.parentNode.hidden = n <= cap; m.textContent = 'Show all ' + n; }
    $('#col-empty').hidden = n;
    const h = [...on, 's'].filter(k => st[k]).map(k => pre(k) + st[k]).concat(st.all ? 'all' : []).join('-');
    if (h != location.hash.slice(1)) history.replaceState(null, '', h ? '#' + h : location.pathname);
  };
  // a change made below the fold brings the first results back under the sticky toolbar
  const go = (s, u) => {
    st = s;
    render();
    const r = u && !C.dialog.top() && (act && act.offsetHeight ? act : G).getBoundingClientRect().top - (bar ? bar.getBoundingClientRect().bottom : 0);
    if (r < 0) scrollBy({ top: r - 8, ...sm() });
  };
  D.addEventListener('click', e => {
    const t = e.target, b = t.closest('[data-k]'), o = t.closest('.col-bar__open');
    $$('.col-pop[open]').forEach(p => { if (b || !p.contains(t)) { p.open = false; if (p.contains(b)) p.firstChild.focus(); } });
    if (b) {
      if (b.ariaDisabled != 'true') go({ ...st, [b.dataset.k]: st[b.dataset.k] == b.dataset.v ? '' : b.dataset.v, all: 0 }, 1);
      // a removed chip hides itself: keep keyboard focus in the toolbar
      if (b.hidden) (C.focusables(act || bar)[0] || C.focusables(bar)[0]).focus({ preventScroll: true });
    } else if (t.closest('[data-clear]')) go({ s: st.s }, 1);
    else if (t.closest('#col-all')) { const c = L[cap]; go({ ...st, all: 1 }); $('a', c).focus(); }
    else if (o) C.dialog.open(sheet, o);
  });
  D.addEventListener('change', e => { if (e.target.matches('.col-sort')) go({ ...st, s: e.target.value }, 1); });
  D.addEventListener('keydown', e => { if (e.key == 'Escape') $$('.col-pop[open]').forEach(p => { p.open = false; p.firstChild.focus(); }); });
  $$('.col-pop').forEach(p => p.addEventListener('focusout', e => { if (!p.contains(e.relatedTarget)) p.open = false; }));
  C.on('dialog', e => { if (e.el == sheet && !e.open) go(st, 1); });
  read();
  render();
  // Back restores the hash (read above) and the scroll position kept in sessionStorage
  const nv = performance.getEntriesByType('navigation')[0];
  if (nv && nv.type == 'back_forward') scrollTo(0, C.session.get(K, 0));
  addEventListener('pagehide', () => C.session.set(K, scrollY));
  addEventListener('hashchange', () => { read(); render(); });
}
