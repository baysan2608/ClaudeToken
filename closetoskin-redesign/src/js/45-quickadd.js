// 45-quickadd: desktop quick add on product cards (F16). Built only with QUICK_ADD and a fine pointer, so touch devices get
// no quick-add DOM at all. Works on any page with cards (collections, home bestsellers, PDP picks). Owner: WP2.
const C = window.CTS, { $, $$, esc } = C;
if (C.cfg.qa && C.fine()) {
  $$('main .card[data-item]').forEach(card => {
    const it = JSON.parse(card.dataset.item), vs = it.vs || [], u = k => [...new Set(vs.map(v => v[k]))], cols = u(1), sz = u(2).filter(Boolean),
      dots = $$('.card__dots i', card), t = esc(it.t), B = (c, a, l, x) => `<button class="${c}" type="button" ${a} aria-label="${l}">${x}</button>`;
    if (vs[0]) card.insertAdjacentHTML('beforeend', `<div class="qa"><div class="qa__in" role="group" aria-label="Quick add: ${t}">${cols[1]
      ? `<div class="qa__r">${cols.map((c, i) => B('qa__sw', `aria-pressed="${!i}" data-c="${esc(c)}"`, esc(c), `<i style="background:${dots[i] ? dots[i].style.background : ''}"></i>`)).join('')}<span class="qa__n">${esc(cols[0])}</span></div>` : ''}<div class="qa__r">${sz[0]
      ? sz.map(s => B('qa__b', `data-s="${s}"`, `Add ${t}, size ${s}`, s)).join('') + `<a class="qa__fit" href="${C.url('/pages/wool-silk-guide/#size')}" data-open-size>Find my size</a>`
      : B('qa__b qa__add', 'data-s=""', `Add ${t} to cart`, 'Add')}</div></div></div>`);
  });
  // capture phase, so the shell's generic [data-open-size] handler does not also open the sheet without onUse
  document.addEventListener('click', e => {
    const t = e.target, q = t.closest('.qa');
    if (!q) return;
    const it = JSON.parse(q.parentNode.dataset.item), sw = t.closest('.qa__sw'), b = t.closest('.qa__b'), p = $('[aria-pressed=true]', q);
    if (sw) {
      $$('.qa__sw', q).forEach(x => x.setAttribute('aria-pressed', x == sw));
      $('.qa__n', q).textContent = sw.dataset.c;
    } else if (b) {
      const v = it.vs.find(x => (!p || x[1] == p.dataset.c) && x[2] == b.dataset.s);
      if (C.cart) C.cart.add([{ id: v[0], q: 1, h: it.h, t: it.t, c: v[1], s: v[2], p: v[3], i: it.i, u: it.u, vs: it.vs }], { from: b });
      else location.href = C.url(it.u);
    } else if (t.closest('.qa__fit') && C.size && C.size.available()) {
      e.preventDefault();
      e.stopPropagation();
      C.size.open({ opener: t, onUse: s => { const x = $(`[data-s="${s}"]`, q); if (x) x.focus(); } });
    }
  }, true);
}
