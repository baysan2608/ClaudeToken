// 45-quickadd: desktop quick add on product cards (F16). Built only with QUICK_ADD and a fine pointer, so touch devices get
// no quick-add DOM at all. Works on any page with cards (collections, home bestsellers, PDP picks). Owner: WP2.
const C = window.CTS, { $, $$, esc } = C;
if (C.cfg.qa && C.fine()) {
  $$('main .card[data-item]').forEach(card => {
    const it = JSON.parse(card.dataset.item), u = k => [...new Set(it.vs.map(v => v[k]))], cols = u(1), sz = u(2).filter(Boolean),
      dots = $$('.card__dots i', card), hex = (card.dataset.hex || '').split(' ');   // dots cover 4 colours; data-hex all
    card.insertAdjacentHTML('beforeend', `<div class="qa" role="group" aria-label="Add ${esc(it.t)}">${cols[1]
      ? `<p>${cols.map((c, i) => `<button class="qa-c" aria-pressed="${!i}" aria-label="${esc(c)}" style="background-color:${hex[i] || (dots[i] || card).style.background}"></button>`).join('')}<span>${esc(cols[0])}</span></p>` : ''}<p>${sz[0]
      ? sz.map(s => `<button class="qa-s" data-s="${s}">${s}</button>`).join('') + `<a href="${C.url('/pages/wool-silk-guide/#size')}" data-open-size>Find my size</a>`
      : '<button class="qa-s qa-add" data-s="">Add</button>'}</p></div>`);
  });
  // "Find my size" is a plain [data-open-size] link: the shell opens the size sheet, focus comes back to the strip.
  // The colour shown in the strip's <span> is the chosen one; single-colour pieces have no colour row.
  document.addEventListener('click', e => {
    const t = e.target, q = t.closest('.qa'), c = t.closest('.qa-c'), b = t.closest('.qa-s');
    if (c) {
      $$('.qa-c', q).forEach(x => { x.ariaPressed = x == c; });
      $('span', q).textContent = c.ariaLabel;
    } else if (b) {
      const it = JSON.parse(q.parentNode.dataset.item), p = $('span', q), v = it.vs.find(x => (!p || x[1] == p.textContent) && x[2] == b.dataset.s);
      if (v && C.cart) C.cart.add([{ ...it, id: v[0], q: 1, c: v[1], s: v[2], p: v[3] }], { from: b });
    }
  });
}
