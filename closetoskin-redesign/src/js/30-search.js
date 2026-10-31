// 30-search: the search overlay and the /search/ page (§2.6, F9). Owner: WP4 search + size.
// Index rows come from CTS.index() (cts/search.py). k starts with the compact code; every query word must start a token
// of k, or the compact query must equal or prefix the code. Enter is the foundation's [data-search-form] submit
// (-> /search/#q-term); the page reads that hash on load and on hashchange. Messages sit in data-t; row, chip and card
// markup in <template id="srch-…"> ({x} = escaped text, {X} = markup built here; empty data-x hides a part).
const C = window.CTS, { $, $$, esc, url, money, dialog } = C;
// ø and æ stay (k has both "trøye" and "troye"); other accents go (Amélie -> amelie)
const fold = s => String(s || '').toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '');
const words = s => fold(s).split(/[^a-z0-9%øæ]+/).filter(Boolean);
const has = (k, w) => (' ' + k).includes(' ' + w);
// rank: collections/pages, exact code, pure silk first (silk queries) or most wool first (warm queries), bestseller,
// name match, index order. The fibre rule sits above bestseller so "silke" opens with the 9 pure-silk pieces.
const find = async q => {
  const ws = words(q), cq = fold(q).replace(/[\s_\-/.]+/g, ''), hits = [], pick = f => hits.filter(f).map(h => h[0]);
  const silk = /\bsilk/.test(ws), warm = /\b(varm|warm|therm)/.test(ws);
  (ws[0] ? await C.index() : []).forEach((r, i) => {
    const k = r.k || '', cc = r.type ? '' : k.split(' ')[0], n = words(r.n).join(' ');
    // one sort key, most significant first: type, exact code, fibre rule (offset 100), bestseller, name match, index
    if (ws.every(w => has(k, w)) || cc.startsWith(cq)) hits.push([r, (((((r.type ? 0 : 2) + (cc !== cq)) * 200 + 100
      + (silk ? r.w !== 'silk' : warm ? -(r.wool || 0) : 0)) * 2 + !r.b) * 2 + !ws.some(w => has(n, w))) * 1e3 + i]);
  });
  hits.sort((a, b) => a[1] - b[1]);
  return [pick(h => h[0].type), pick(h => !h[0].type)];
};
const fill = (id, o) => $('#' + id).innerHTML.replace(/\{(\w)\}/g, (_, k) => (k < 'a' ? o[k] : esc(o[k] || '')) || '');
// "find my size" opens the sheet in place where the page has one (the shell's [data-open-size]), else follows the link
const chip = r => fill('srch-chip', { u: url(r.u), n: r.n, C: r.count && ' · ' + r.count + ' pieces' }).replace('#size"', '#size" data-open-size');
// zero results: "nothing found for 'x'. Try a style, or browse:" (data-t), or the plain prompt without a query
const none = (el, q, off) => { const m = $('.srch-msg', el), t = m.dataset.t; el.hidden = off; m.textContent = q ? t.replace('%s', q) : t.split('. ')[1]; };
const all = n => n + ' result' + (n > 1 ? 's' : '');
const base = r => ({ u: url(r.u), n: r.n, m: r.m, p: money(r.p), i: url(r.i) });
const row = r => fill('srch-row', base(r));

// overlay: popular + recently viewed before typing; then up to 3 collection hits, 6 product rows and "See all N results";
// nothing found: the browse block with her six bestsellers (filled once, from the index)
const dlg = $('#search');
if (dlg) {
  const q = $('#srch-q'), res = $('#results'), pre = $('.srch-pre', dlg), no = $('.srch-none', dlg), rv = $('.srch-rv', dlg),
    best = $('[data-best]', dlg);
  let seq = 0, t;
  const run = async () => {
    const v = q.value.trim(), my = ++seq, [cats, items] = await find(v[1] ? v : ''), n = items.length;
    if (my !== seq) return;
    pre.hidden = !!v[1];
    none(no, v, !v[1] || !!(n + cats.length));
    res.innerHTML = (cats[0] ? '<ul class="chips srch-cats">' + cats.slice(0, 3).map(chip).join('') + '</ul>' : '')
      + (n ? '<ul class="srch-rows">' + items.slice(0, 6).map(row).join('') + '</ul>' : '')
      + (n > 1 ? fill('srch-all', { u: url('/search/') + '#q-' + encodeURIComponent(v.toLowerCase().replace(/\s+/g, '-')), n: all(n) }) : '');
    if (!no.hidden && !best.firstChild) best.innerHTML = (await C.index()).filter(r => r.b).map(row).join('');
  };
  q.addEventListener('input', () => { clearTimeout(t); t = setTimeout(run, 150); });
  $$('[data-open-search]').forEach(b => { b.onclick = () => {
    dialog.open(dlg, b);
    q.focus();
    C.index();
    run();
    if (C.recent) C.recent.render($('div', rv), { title: '', max: 4 }).then(c => { rv.hidden = !c; });
  }; });
  // a link to this same page (a hash, "See all" on /search/) or to find my size (when the page has the sheet) closes the overlay
  dlg.addEventListener('click', e => {
    const a = e.target.closest('a[href]');
    if (a && (a.pathname === location.pathname || (a.matches('[data-open-size]') && C.size.available()))) dialog.close(dlg);
  });
}

// /search/ page: collection hits, then every matching piece as a product card (shell.card markup)
const P = $('#srch-page');
if (P) {
  const q = $('#srch-pq'), cnt = $('.srch-count', P), cats = $('.srch-cats', P), grid = $('.srch-grid', P), no = $('.srch-none', P);
  let seq = 0;
  const card = r => {
    const c = r.c || [];
    return fill('srch-card', { ...base(r), i: url(r.i.replace(/width=\d+/, 'width=' + Math.min(540, r.iw))), f: r.fc,
      a: r.n + (r.t ? ' ' + r.m : ', ' + r.m.toLowerCase()), b: r.b && 1, c: c[1] && c.length,
      D: c.slice(0, 4).map(h => `<i style="background:${esc(h)}"></i>`).join('') });
  };
  // the query is the plain #q-term hash (it survives Back and the preview)
  const go = async () => {
    let v = '';
    try { v = decodeURIComponent((location.hash.match(/^#q-(.*)/) || [])[1] || '').replace(/-/g, ' ').trim(); } catch (e) {}
    const my = ++seq;
    q.value = v;
    no.hidden = !!v;
    const [c, items] = await find(v), n = items.length;
    if (my !== seq) return;
    cats.innerHTML = c.map(chip).join('');
    cats.hidden = !c[0];
    grid.innerHTML = items.map(card).join('');
    grid.hidden = !n;
    cnt.textContent = n ? all(n) + " for '" + v + "'" : '';
    none(no, c[0] ? '' : v, !!n);   // no pieces: the browse block too (plain prompt when a collection matched, e.g. "gave")
    document.documentElement.classList.remove('srch-pending');   // the browse block stays out of view until results are known (no layout shift)
  };
  // only a search hash (or none, after Back) is a new query; the skip link (#main) and other in-page links keep the results
  addEventListener('hashchange', () => /^(#q-|$)/.test(location.hash) && go());
  go();
}
