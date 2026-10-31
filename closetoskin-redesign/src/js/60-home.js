// 60-home: the "which one feels right?" finder (F11, home + guide), the taupe band's centre line (§6), the style-tile
// arrows, and the 404 "recently viewed" strip. Owner: WP5 home & pages. Finder data: #finder-data (cts/home.py).
const C = window.CTS, { $, $$, esc, money, url } = C;

// ---------------------------------------------------------------- finder
const F = $('[data-finder]'), J = $('#finder-data');
if (F && J) {
  const d = JSON.parse(J.textContent), st = {}, by = {}, out = $('[data-out]', F), steps = $$('[data-step]', F);
  d.items.forEach(x => { by[x.h] = x; });
  F.hidden = false;   // hidden without JS: the fibre cards above still link to every blend
  // the chosen size in colour c, if it can be bought
  const vr = (x, c) => x.vs.find(v => v[1] === c && v[2] === st.size && v[4]);
  // catalogue image at width n; in the review copy the JSON path is a bundled /img/ file, so it goes through CTS.url()
  const src = (x, n) => esc(url(x.m.replace(/width=\d+/, 'width=' + n)));
  const card = x => {
    const cs = Object.keys(x.k), c0 = cs.find(c => vr(x, c)) || cs[0], n = 'fc-' + x.h;
    return '<li data-h="' + esc(x.h) + '"><a class="card__link" href="' + esc(url('/products/' + x.h + '/')) + '"><span class="card__media"><img src="'
      + src(x, 360) + '" srcset="' + [360, 540].filter(w => w <= x.mw).map(w => src(x, w) + ' ' + w + 'w') + '" sizes="(max-width:699px) 44vw, 290px" width="360" height="'
      + Math.round(360 * x.mh / x.mw) + '" alt="' + esc(x.a) + '"></span><span class="card__name">' + esc(x.t) + '</span></a><p class="card__price" data-pr></p><p class="small">'
      + esc(d.f[x.w].r) + '</p><fieldset><legend class="small">Colour: <span data-cn></span></legend><div class="chips">'
      + cs.map((c, i) => '<input class="vh" type="radio" name="' + n + '" id="' + n + i + '" value="' + esc(c) + '"' + (c === c0 ? ' checked' : '')
        + '><label class="chip home-sw" for="' + n + i + '"><i style="background:' + esc(x.k[c]) + '"></i><span class="sr-only">' + esc(c) + '</span></label>').join('')
      + '</div></fieldset><button class="btn btn--block" type="button" data-add></button></li>';
  };
  const sync = li => {
    const x = by[li.dataset.h], c = $('input:checked', li).value, v = vr(x, c), b = $('[data-add]', li);
    $('[data-cn]', li).textContent = c;
    $('[data-pr]', li).textContent = v ? money(v[3]) : '';
    b.disabled = !v;
    b.innerHTML = v ? '<span>Add to cart ·</span> <span>' + money(v[3]) + ' · ' + st.size + '</span>' : 'Choose another colour';
  };
  // same ranking as cts/home.py rank(): warmth in PREF[cold] order, then price; items are in catalogue order
  const render = scroll => {
    if (!st.cold || !st.cover || !st.size) return;
    const pref = d.pref[st.cold], g = d.g[st.cover];
    const picks = d.items.filter(x => x.g === st.cover).sort((a, b) => pref.indexOf(a.w) - pref.indexOf(b.w) || a.p - b.p).slice(0, 2);
    const top = picks[0].w, n = g.c[top];
    const note = g.one ? 'Our ' + g.s + ' come only in ' + d.f[g.one].l + '.'
      : top !== pref[0] ? 'No ' + g.s + ' in ' + d.f[pref[0]].l + ' yet; these are the closest by wool content.' : '';
    out.innerHTML = (note ? '<p class="small">' + esc(note) + '</p>' : '') + '<ul class="grid home-res">' + picks.map(card).join('')
      + '</ul><a class="btn-text" href="' + esc(url('/collections/' + st.cover + '/#f' + top)) + '">'
      + esc((n > 2 ? 'See all ' + n + ' ' : n > 1 ? 'See both ' : 'See ') + g.s + ' in ' + d.f[top].s) + '</a>';
    $$('li[data-h]', out).forEach(sync);
    const t = out.getBoundingClientRect().top;
    if (scroll && (t < 80 || t > innerHeight * 0.6)) out.scrollIntoView({ block: 'start', behavior: C.reduced() ? 'auto' : 'smooth' });
  };
  // each step appears after the previous answer
  const answer = (i, scroll) => {
    if (steps[i + 1]) steps[i + 1].hidden = false;
    render(scroll || !out.firstChild);
  };
  const setSize = s => {
    const r = $('input[name=size][value="' + s + '"]', F);
    if (r) { r.checked = true; st.size = s; answer(2, 1); }
  };
  F.addEventListener('submit', e => e.preventDefault());
  F.addEventListener('click', e => {
    const b = e.target.closest('button[data-v]'), a = e.target.closest('[data-finder-size]'), add = e.target.closest('[data-add]');
    if (b) {
      const g = b.closest('[data-step]');
      $$('button', g).forEach(x => x.setAttribute('aria-pressed', x === b));
      st[g.dataset.step] = b.dataset.v;
      answer(steps.indexOf(g));
    } else if (a && C.size && C.size.available()) {
      e.preventDefault();
      C.size.open({ opener: a, onUse: setSize });
    } else if (add) {
      const li = add.closest('li'), x = by[li.dataset.h], c = $('input:checked', li).value, v = vr(x, c);
      if (!v) return;
      const line = { id: v[0], q: 1, h: x.h, t: x.t, c, s: st.size, p: v[3], i: x.m.replace(/width=\d+/, 'width=160'), u: '/products/' + x.h + '/', vs: x.vs };
      if (C.cart) C.cart.add(line, { from: add }); else location.href = url(line.u);
    }
  });
  F.addEventListener('change', e => {
    const x = e.target;
    if (x.name === 'size') { st.size = x.value; answer(2, 1); } else if (x.closest('[data-out]')) sync(x.closest('li'));
  });
}

// ---------------------------------------------------------------- taupe band: the line nearest the centre is taupe-ink
// The observer only says when lines cross the centre band; two short lines can sit in it at once, so pick the nearer.
const L = $('[data-about-lines]');
if (L && window.IntersectionObserver && !C.reduced()) {
  const lis = $$('li', L), mid = l => { const r = l.getBoundingClientRect(); return Math.abs(r.top + r.height / 2 - innerHeight / 2); };
  const io = new IntersectionObserver(() => {
    const on = lis.reduce((a, l) => (mid(l) < mid(a) ? l : a));
    lis.forEach(l => l.classList.toggle('on', l === on));
  }, { rootMargin: '-45% 0px -45% 0px', threshold: [0, 0.5, 1] });
  lis.forEach(l => io.observe(l));
  lis[0].classList.add('on');
  L.classList.add('io');
}

// ---------------------------------------------------------------- style tiles: previous / next (CSS shows them on desktop)
const T = $('[data-tile-track]');
if (T) $$('[data-tiles]').forEach(b => b.addEventListener('click', () =>
  T.scrollBy({ left: b.dataset.tiles * T.clientWidth * 0.75, behavior: C.reduced() ? 'auto' : 'smooth' })));

// ---------------------------------------------------------------- 404: recently viewed (WP1's CTS.recent; hidden when empty)
const R = $('#pg-rv');
if (R && C.recent) C.recent.render(R, { max: 4 });
