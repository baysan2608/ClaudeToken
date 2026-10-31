// 50-product: PDP gallery (F4), buy form with size-must-be-chosen (F3), sticky phone bar (F14), complete the line (F10).
// Owner: WP1 product. Recently viewed lives in 55-recent.js.
const C = window.CTS, { $, $$, money } = C;
const L = (el, ev, fn, o) => el.addEventListener(ev, fn, o), P = { passive: true }, PS = { preventScroll: true };
const smooth = () => (C.reduced() ? 'auto' : 'smooth');
const centre = el => el.scrollIntoView({ block: 'center', behavior: smooth() });
const txt = (el, t) => { if (el) el.textContent = t; };
const all = (s, t) => $$(s).forEach(x => txt(x, t));
const ASK = 'Please choose your size';

// gallery: thumbnails move the swipe track (slides are 100% wide, 8px apart); the phone counter follows the scroll
const track = $('.pdp-track'), th = $$('.pdp-thumb');
if (th[0]) {
  th.forEach((t, i) => L(t, 'click', () => track.scrollTo({ left: i * (track.clientWidth + 8), behavior: smooth() })));
  L(track, 'scroll', () => {
    const i = Math.round(track.scrollLeft / track.clientWidth);
    all('[data-n]', i + 1);
    th.forEach((t, k) => t.setAttribute('aria-current', k === i));
  }, P);
}

const form = $('#atc-form');
const init = () => {
  const base = JSON.parse(form.dataset.item), vs = base.vs;
  const main = $('#atc-main'), fs = $('#size-fs'), msg = $('#size-msg');
  const bar = $('#pdp-bar'), bb = $('[data-bar-atc]'), ctl = $('#ctl'), sel = $('#ctl-size');
  const chips = $$('#pdp-bar [data-s]'), bi = $('#pdp-bar i');
  const val = n => ($('[name=' + n + ']:checked', form) || {}).value || '';
  const radio = s => $('#pdp-s-' + s);
  const pick = () => vs.find(v => v[1] === val('colour') && v[2] === val('size'));
  const price = () => money((pick() || vs.find(v => v[1] === val('colour')) || vs[0])[3]);
  const line = (v, b) => ({ ...(b || base), id: v[0], c: v[1], s: v[2], p: v[3], q: 1 });
  let busy = 0, ctlSync = () => {};
  // one state for the main button, the sticky bar and complete the line (F3d)
  const sync = () => {
    const s = val('size'), sw = $(':checked+.pdp-col i', form), pr = price();
    all('[data-cname]', val('colour'));
    all('[data-sname]', s || 'choose your size');
    all('[data-price]', pr);
    if (sw && bi) bi.style.background = sw.style.background;
    chips.forEach(b => b.setAttribute('aria-pressed', b.dataset.s === s));
    if (s && fs) { fs.classList.remove('needs-size'); txt(msg, ''); }
    ctlSync();
    if (busy) return;
    txt(main, !fs || s ? 'Add to cart · ' + pr : 'Choose your size');
    txt(bb, !fs ? 'Add to cart' : s ? 'Add · ' + pr : 'Choose size');
  };
  // CTS.cart (WP3) merges, saves, flies the butterfly and opens the drawer; the button says "Added ✓" for 1.6s
  const add = (btn, lines, btns) => {
    if (busy || !C.cart || !lines[0]) return;
    C.cart.add(lines, { from: btn });
    busy = 1;
    btns.forEach(b => txt(b, 'Added ✓'));
    setTimeout(() => { busy = 0; sync(); }, 1600);
  };
  // F3: no size, no add. Centre the size fieldset, outline it, say so, focus the first size.
  const buy = btn => {
    if (fs && !val('size')) {
      fs.classList.add('needs-size');
      txt(msg, ASK);
      centre(fs);
      return $('input', fs).focus(PS);
    }
    add(btn, [pick()].filter(v => v && v[4]).map(v => line(v)), [main, bb]);
  };
  L(form, 'submit', e => { e.preventDefault(); buy(main); });
  L(form, 'change', sync);
  // the find-my-size sheet (or anything else) picked a size
  C.on('size', d => { const r = d && radio(d.size); if (r) r.checked = true; sync(); });

  if (bar) {
    // one handler: Add, a size chip (checks the form's radio, which fires its change), or the colour (back to the fieldset)
    L(bar, 'click', e => {
      const b = e.target.closest('button');
      if (!b) return;
      if (b === bb) return buy(bb);
      if (b.dataset.s) return radio(b.dataset.s).click();
      const r = $('[name=colour]:checked', form);
      centre(r.parentNode);
      r.focus(PS);
    });
    // shown once the main button has scrolled away; `inert` + display:none while hidden (F14)
    const upd = () => {
      const show = innerWidth < 1024 && main.getBoundingClientRect().top < 0;
      if (show === bar.hidden) bar.hidden = bar.inert = !show;
    };
    L(window, 'scroll', upd, P);
    upd();
  }

  // F10 complete the line: one size for every ticked piece, each in your colour if it has it
  if (ctl) {
    ctl.hidden = false;   // rendered hidden: without JS it can't add anything
    const btn = $('#ctl-add'), cmsg = $('#ctl-msg');
    const rows = $$('li[data-item]', ctl).map(li => ({ b: JSON.parse(li.dataset.item), cb: $('input', li), note: $('.pdp-note', li) }));
    const variant = r => {
      const c = val('colour'), cols = [...new Set(r.b.vs.map(v => v[1]))], col = cols.includes(c) ? c : cols[0], many = cols[1];
      txt(r.note, col === c ? '' : ' — ' + (many ? 'in ' : '') + col.toLowerCase() + (many ? '' : ' only'));
      return r.b.vs.find(v => v[1] === col && (!sel.value || v[2] === sel.value)) || r.b.vs[0];
    };
    const ticked = () => rows.map(r => [variant(r), r]).filter(x => x[1].cb.checked);
    ctlSync = () => {
      sel.value = val('size');
      if (sel.value) txt(cmsg, '');
      const on = ticked(), n = on.length;
      if (!busy) txt(btn, n ? 'Add ' + n + ' piece' + (n > 1 ? 's' : '') + ' to cart · ' + money(on.reduce((a, x) => a + x[0][3], 0)) : 'Choose pieces to add');
    };
    // a ticked box, or the size select: that checks the form's radio (its change syncs everything; "Choose" snaps back)
    L(ctl, 'change', e => {
      const r = e.target === sel && radio(sel.value);
      r ? r.click() : sync();
    });
    L(btn, 'click', () => {
      if (!sel.value) { txt(cmsg, ASK); return sel.focus(); }
      add(btn, ticked().filter(x => x[0][4]).map(x => line(x[0], x[1].b)), [btn]);
    });
  }
  sync();
};
if (form) init();   // every PDP's #atc-form carries data-item (cart_base JSON)
