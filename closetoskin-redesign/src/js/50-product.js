// 50-product: PDP gallery (F4), buy form with size-must-be-chosen (F3), sticky phone bar (F14), complete the line (F10).
// Owner: WP1 product. Recently viewed lives in 55-recent.js.
const C = window.CTS, { $, $$, money } = C, W = window;
const L = (el, ev, fn, o) => el.addEventListener(ev, fn, o), P = { passive: true }, PS = { preventScroll: true };
const smooth = () => (C.reduced() ? 'auto' : 'smooth');
const centre = el => el.scrollIntoView({ block: 'center', behavior: smooth() });
const txt = (el, t) => { if (el) el.textContent = t; };
const all = (s, t) => $$(s).forEach(x => txt(x, t));
const ASK = 'Please choose your size';

// gallery: thumbnails move the swipe track; the phone counter follows the scroll
const gal = $('.pdp-gal'), track = gal && $('.pdp-track', gal);
if (track) {
  const sl = $$('.pdp-slide', track), th = $$('.pdp-thumb', gal);
  const go = i => { all('[data-n]', i + 1); th.forEach((t, k) => t.setAttribute('aria-current', k === i)); };
  th.forEach((t, i) => L(t, 'click', () => track.scrollTo({ left: sl[i].offsetLeft - sl[0].offsetLeft, behavior: smooth() })));
  L(track, 'scroll', () => go(Math.round(track.scrollLeft / track.clientWidth)), P);
}

const form = $('#atc-form');
const init = () => {
  const base = JSON.parse(form.dataset.item), vs = base.vs;
  const main = $('#atc-main'), fs = $('#size-fs'), msg = $('#size-msg');
  const bar = $('#pdp-bar'), bb = $('[data-bar-atc]'), ctl = $('#ctl'), sel = $('#ctl-size');
  const chips = bar ? $$('[data-s]', bar) : [], bi = bar && $('i', bar);
  const val = n => ($('[name=' + n + ']:checked', form) || {}).value || '';
  const radio = s => $('#pdp-s-' + s);
  const pick = () => vs.find(v => v[1] === val('colour') && v[2] === val('size'));
  const price = () => money((pick() || vs.find(v => v[1] === val('colour')) || vs[0])[3]);
  const line = v => ({ ...base, id: v[0], c: v[1], s: v[2], p: v[3], q: 1 });
  let busy = 0, ctlSync = () => {};
  const labels = () => {
    if (busy) return;
    const ok = !fs || val('size');
    txt(main, ok ? 'Add to cart · ' + price() : 'Choose your size');
    txt(bb, !fs ? 'Add to cart' : ok ? 'Add · ' + price() : 'Choose size');
    ctlSync();
  };
  const sync = () => {
    const s = val('size'), sw = $(':checked+.pdp-col i', form);
    all('[data-cname]', val('colour'));
    all('[data-sname]', s || 'choose your size');
    all('[data-price]', price());
    if (sw && bi) bi.style.background = sw.style.background;
    chips.forEach(b => b.setAttribute('aria-pressed', b.dataset.s === s));
    if (s && fs) { fs.classList.remove('needs-size'); txt(msg, ''); }
    labels();
  };
  const add = (btn, lines, btns) => {
    if (busy || !C.cart || !lines.length) return;
    C.cart.add(lines, { from: btn });
    busy = 1;
    btns.forEach(b => txt(b, 'Added ✓'));
    setTimeout(() => { busy = 0; labels(); }, 1600);
  };
  // F3: no size, no add. Centre the size fieldset, outline it, say so, focus the first size.
  const buy = btn => {
    if (fs && !val('size')) {
      fs.classList.add('needs-size');
      txt(msg, ASK);
      centre(fs);
      return $('input', fs).focus(PS);
    }
    add(btn, [pick()].filter(v => v && v[4]).map(line), [main, bb]);
  };
  L(form, 'submit', e => { e.preventDefault(); buy(main); });
  L(form, 'change', e => { if (e.target.name === 'size') C.emit('size', { size: e.target.value }); sync(); });
  // the find-my-size sheet (or anything else) picked a size
  C.on('size', d => { const r = d && radio(d.size); if (r) r.checked = true; sync(); });

  if (bar) {
    L(bb, 'click', () => buy(bb));
    chips.forEach(b => L(b, 'click', () => { const r = radio(b.dataset.s); if (!r.checked) r.click(); }));
    const tc = $('[data-to-colour]', bar);
    if (tc) L(tc, 'click', () => { const r = $('[name=colour]:checked', form); centre(r.parentNode); r.focus(PS); });
    // shown once the main button has scrolled away; `inert` + display:none while hidden (F14)
    const upd = () => {
      const show = innerWidth < 1024 && main.getBoundingClientRect().top < 0;
      if (show === bar.hidden) bar.hidden = bar.inert = !show;
    };
    L(W, 'scroll', upd, P);
    upd();
  }

  // F10 complete the line: one size for every ticked piece, each in your colour if it has it
  if (ctl) {
    const btn = $('#ctl-add'), cmsg = $('#ctl-msg');
    const rows = $$('li[data-item]', ctl).map(li => ({ b: JSON.parse(li.dataset.item), cb: $('input', li), note: $('.pdp-note', li) }));
    const variant = r => {
      const c = val('colour'), cols = [...new Set(r.b.vs.map(v => v[1]))], col = cols.includes(c) ? c : cols[0], many = cols[1];
      txt(r.note, col === c ? '' : ' — ' + (many ? 'in ' : '') + col.toLowerCase() + (many ? '' : ' only'));
      return r.b.vs.find(v => v[1] === col && (!sel.value || v[2] === sel.value)) || r.b.vs[0];
    };
    ctlSync = () => {
      sel.value = val('size');
      if (sel.value) txt(cmsg, '');
      const on = rows.map(variant).filter((v, i) => rows[i].cb.checked), n = on.length;
      txt(btn, n ? 'Add ' + n + ' piece' + (n > 1 ? 's' : '') + ' to cart · ' + money(on.reduce((a, v) => a + v[3], 0)) : 'Choose pieces to add');
    };
    L(ctl, 'change', e => {
      if (e.target !== sel) return labels();
      const r = radio(sel.value);
      if (r) r.click(); else { $$('input', fs).forEach(x => { x.checked = false; }); sync(); }
    });
    L(btn, 'click', () => {
      if (!sel.value) { txt(cmsg, ASK); return sel.focus(); }
      add(btn, rows.map(variant).filter((v, i) => rows[i].cb.checked && v[4]).map(line), [btn]);
    });
  }
  sync();
};
if (form && form.dataset.item) init();
