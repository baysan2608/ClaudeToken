// 90-demo-checkout: the animated demo checkout on /checkout/ (review copy only; bundled with DEMO_CHECKOUT). Owner: WP3 cart.
// Steps: details -> delivery -> payment -> confirmation. Nothing leaves the page: no fetch, no form submission, no card fields,
// and nothing typed is stored anywhere (the details live only in the inputs). Markup: cts/checkout.py.
const C = window.CTS, { $, $$, esc, money, url } = C;
const NAMES = ['your details', 'delivery', 'payment', 'confirmation'];
const RULES = {
  email: v => /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(v),
  name: v => v.length > 1,
  address: v => v.length > 2,
  postcode: v => /^\d{4}$/.test(v),
  city: v => v.length > 1,
  phone: v => v.replace(/\D/g, '').replace(/^(0047|47)(?=\d{8}$)/, '').length === 8,
};

function init(root) {
  const form = $('#co-form'), grid = $('#co-grid'), empty = $('#co-empty'), live = $('#co-live'), sum = $('#co-sum');
  const tb = $('.co-sum__btn'), back = $('.co-back');
  let step = 1, done = false, busy = false, snap = [];
  const set = (s, t) => $$(s).forEach(el => { el.textContent = t; });
  const val = n => (form.elements[n].value || '').trim();
  // focus after the tap has finished, so touch browsers don't hand focus back to the button
  const later = (el, keep) => setTimeout(() => el.focus({ preventScroll: !!keep }), 0);
  const say = t => { live.textContent = ''; setTimeout(() => { live.textContent = t; }, 50); };

  // order summary: cart lines with images, subtotal, free delivery, total, VAT included (frozen once the demo order is placed)
  const paint = () => {
    const xs = done ? snap : C.cart.items(), tot = xs.reduce((a, x) => a + x.p * x.q, 0);
    grid.hidden = !xs.length;
    empty.hidden = !!xs.length;
    back.hidden = done || !xs.length;
    $('#co-lines').innerHTML = xs.map(x => '<li><img src="' + esc(url(x.i)) + '" alt="" width="64" height="80"><div><p>' + esc(x.t)
      + '</p><p class="small">' + esc([x.c, x.s, x.q > 1 ? 'qty ' + x.q : ''].filter(Boolean).join(' · ')) + '</p></div><span class="num">'
      + money(x.p * x.q) + '</span></li>').join('');
    set('[data-co-sub]', money(tot));
    set('[data-co-total]', money(tot));
    set('[data-co-vat]', '(' + money(Math.round(tot * 20) / 100) + ')');
  };
  const toggle = open => {
    tb.setAttribute('aria-expanded', String(open));
    sum.classList.toggle('open', open);
    set('[data-co-show]', (open ? 'hide' : 'show') + ' order summary');
  };
  tb.addEventListener('click', () => toggle(tb.getAttribute('aria-expanded') !== 'true'));
  C.on('cart', () => { if (!done) paint(); });

  // validation in her brand: brown outline, an ink icon and words; never red. Checked on Continue (not on blur, so a message
  // never shifts the button under a finger mid-tap), then live while a flagged field is corrected.
  const check = (n, show) => {
    const i = form.elements[n], good = RULES[n](val(n)), e = $('#co-' + n + '-e');
    if (show || i.hasAttribute('aria-invalid')) {
      if (good) i.removeAttribute('aria-invalid'); else i.setAttribute('aria-invalid', 'true');
      e.hidden = good;
    }
    return good;
  };
  form.addEventListener('input', e => { const n = e.target.name; if (RULES[n] && e.target.hasAttribute('aria-invalid')) check(n, 1); });

  const fill = () => {
    set('[data-co-addr]', [val('name'), val('address'), val('postcode') + ' ' + val('city')].join(', '));
    set('[data-co-name]', val('name'));
    set('[data-co-first]', val('name').split(/\s+/)[0]);
    set('[data-co-mail]', val('email'));
  };
  const go = n => {
    const cur = $('[data-step="' + step + '"]'), nx = $('[data-step="' + n + '"]');
    fill();
    cur.hidden = true;
    nx.hidden = false;
    nx.classList.remove('co-in');
    void nx.offsetWidth;
    nx.classList.add('co-in');
    step = n;
    $$('#co-steps li').forEach((li, i) => {
      li.classList.toggle('done', i < n - 1);
      if (i === n - 1) li.setAttribute('aria-current', 'step'); else li.removeAttribute('aria-current');
    });
    set('[data-co-n]', n);
    set('[data-co-t]', NAMES[n - 1]);
    say('Step ' + n + ' of 4: ' + NAMES[n - 1]);
    later($('h2', nx), 1);
    scrollTo({ top: 0, behavior: C.reduced() ? 'auto' : 'smooth' });
  };
  const pay = () => {
    const b = $('.co-paybtn'), p = $('[name=pay]:checked', form);
    busy = true;
    b.setAttribute('aria-disabled', 'true');
    b.classList.add('is-busy');
    set('[data-co-paylabel]', 'Processing…');
    say('Processing the demo payment');
    setTimeout(() => {
      snap = C.cart.items();
      done = true;
      set('[data-co-no]', '#' + (1000 + Math.floor(Math.random() * 9000)));   // a demo number, never a real order
      set('[data-co-paid]', $('label[for="' + p.id + '"]').textContent);
      C.cart.set([]);
      paint();
      grid.classList.add('is-done');
      toggle(true);
      go(4);
      busy = false;
    }, 1200);
  };

  form.addEventListener('submit', e => {
    e.preventDefault();
    if (busy || done) return;
    if (step === 1) {
      const bad = Object.keys(RULES).filter(n => !check(n, 1));
      if (bad.length) { later(form.elements[bad[0]]); return say(bad.length > 1 ? bad.length + ' fields need a look' : 'One field needs a look'); }
      go(2);
    } else if (step === 2) go(3);
    else pay();
  });
  form.addEventListener('change', e => {
    if (e.target.name !== 'pay') return;
    const card = e.target.value === 'card';
    $('[data-co-panel=card]').hidden = !card;
    $('[data-co-panel=other]').hidden = card;
    set('[data-co-pname]', $('label[for="' + e.target.id + '"]').textContent);
  });
  root.addEventListener('click', e => {
    const b = e.target.closest('[data-co-go]');
    if (b && !busy && !done) go(+b.dataset.coGo);
  });
  // the drawer's "Go to checkout" points at this page: here it just closes the drawer (the summary is already live)
  $('#checkout').addEventListener('click', e => { e.preventDefault(); C.dialog.close($('#cart')); });
  paint();
}

const root = $('#co');
if (root && C.cart) init(root);
