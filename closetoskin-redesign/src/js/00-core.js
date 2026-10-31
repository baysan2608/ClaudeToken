// 00-core: the shared front-end API, window.CTS. Owner: foundation. See CONTRACTS.md before changing anything here.
const W = window, D = document, H = D.documentElement;
const $ = (s, c = D) => c.querySelector(s);
const $$ = (s, c = D) => [...c.querySelectorAll(s)];
const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const money = n => 'NOK ' + Number(n).toLocaleString('en-US', { maximumFractionDigits: 2 });
const cfg = W.CTS_CFG || {};
// review copies are served from a sub-path with relative links; production leaves CTS_ROOT unset
const ROOT = W.CTS_ROOT;
const url = u => {
  if (ROOT == null || !u || /^(https?:|data:|mailto:|#)/.test(u)) return u;
  const i = u.indexOf('#');
  let p = (i < 0 ? u : u.slice(0, i)).replace(/^\//, '');
  if (p === '' || p.endsWith('/')) p += 'index.html';
  return ROOT + p + (i < 0 ? '' : u.slice(i));
};
// every storage call goes through here: try/catch plus an in-memory fallback (§7)
const mem = {};
const mk = area => ({
  get(k, def) {
    try { const v = W[area].getItem(k); if (v != null) return JSON.parse(v); } catch (e) {}
    return (area + k) in mem ? mem[area + k] : def;
  },
  set(k, v) {
    mem[area + k] = v;
    try { W[area].setItem(k, JSON.stringify(v)); } catch (e) {}
  },
});
const store = mk('localStorage');
const session = mk('sessionStorage');
const on = (name, fn) => D.addEventListener('cts:' + name, e => fn(e.detail));
const emit = (name, detail) => D.dispatchEvent(new CustomEvent('cts:' + name, { detail }));
const mq = q => W.matchMedia && W.matchMedia(q).matches;
const reduced = () => mq('(prefers-reduced-motion: reduce)');
const fine = () => mq('(hover: hover) and (pointer: fine)');
let idx;
const index = () => idx || (idx = fetch(url('/search-index.json')).then(r => r.json()).catch(() => { idx = null; return []; }));
const live = msg => { const l = $('#live'); if (!l) return; l.textContent = ''; setTimeout(() => { l.textContent = msg; }, 30); };
// estimated delivery (F6): Oslo calendar date, dispatch the next weekday, then +2 to +5 weekdays
const HOLIDAYS = ['2026-12-25', '2027-01-01', '2027-03-25', '2027-03-26', '2027-03-29', '2027-05-06', '2027-05-17'];
const WD = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const MO = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const osloDay = now => {
  const [y, m, d] = new Intl.DateTimeFormat('en-CA', { timeZone: 'Europe/Oslo', year: 'numeric', month: '2-digit', day: '2-digit' })
    .format(now).split('-').map(Number);
  return new Date(Date.UTC(y, m - 1, d));
};
const workday = d => d.getUTCDay() % 6 !== 0 && !HOLIDAYS.includes(d.toISOString().slice(0, 10));
const addWorkdays = (d, n) => { d = new Date(d); while (n > 0) { d.setUTCDate(d.getUTCDate() + 1); if (workday(d)) n--; } return d; };
const fmt = (d, m) => WD[d.getUTCDay()] + ' ' + d.getUTCDate() + (m ? ' ' + MO[d.getUTCMonth()] : '');
const eta = (now = new Date()) => {
  const dispatch = addWorkdays(osloDay(now), 1);
  const from = addWorkdays(dispatch, 2), to = addWorkdays(dispatch, 5);
  const text = fmt(from, from.getUTCMonth() !== to.getUTCMonth()) + ' – ' + fmt(to, 1);
  return { dispatch, from, to, text };
};
// one dialog system for cart, menu, search, size sheet, filter sheet: modal, focus-trapped, Esc, focus returns to opener
const stack = [];
const focusables = el => $$('a[href],button:not([disabled]),input:not([disabled]):not([type=hidden]),select:not([disabled]),textarea,summary,[tabindex]:not([tabindex="-1"])', el)
  .filter(x => x.getClientRects().length && !x.closest('[hidden],[inert]') && !(x.closest('details:not([open])') && x.tagName !== 'SUMMARY'));
const later = (fn, ms) => setTimeout(fn, reduced() ? Math.min(ms, 130) : ms);
const dialog = {
  open(el, opener) {
    if (!el) return;
    if (stack.some(s => s.el === el)) return;
    stack.push({ el, opener: opener || D.activeElement });
    el.hidden = false;
    void el.offsetWidth;
    el.classList.add('open');
    const s = $('.scrim');
    if (s) { s.hidden = false; void s.offsetWidth; s.classList.add('open'); }
    H.classList.add('dlg-open');
    const f = $('[autofocus]', el) || focusables(el)[0];
    if (f) f.focus({ preventScroll: true });
    emit('dialog', { el, open: true });
  },
  close(el) {
    const i = el ? stack.findIndex(s => s.el === el) : stack.length - 1;
    if (i < 0) return;
    const [{ el: d, opener }] = stack.splice(i, 1);
    d.classList.remove('open');
    later(() => { if (!d.classList.contains('open')) d.hidden = true; }, 300);
    if (!stack.length) {
      const s = $('.scrim');
      if (s) { s.classList.remove('open'); later(() => { if (!stack.length) s.hidden = true; }, 300); }
      H.classList.remove('dlg-open');
    }
    if (opener && opener.focus && D.contains(opener) && opener.getClientRects().length) opener.focus({ preventScroll: true });
    emit('dialog', { el: d, open: false });
  },
  top: () => (stack.length ? stack[stack.length - 1].el : null),
  isOpen: el => stack.some(s => s.el === el),
};
D.addEventListener('keydown', e => {
  const top = dialog.top();
  if (!top) return;
  if (e.key === 'Escape') { e.preventDefault(); dialog.close(top); return; }
  if (e.key !== 'Tab') return;
  const f = focusables(top);
  if (!f.length) return;
  if (e.shiftKey && (D.activeElement === f[0] || !top.contains(D.activeElement))) { e.preventDefault(); f[f.length - 1].focus(); }
  else if (!e.shiftKey && (D.activeElement === f[f.length - 1] || !top.contains(D.activeElement))) { e.preventDefault(); f[0].focus(); }
});
// focus that escapes the top dialog (e.g. past a radio group) comes back to it
D.addEventListener('focusin', e => {
  const top = dialog.top();
  if (top && !top.contains(e.target) && !e.target.closest('.dlg')) { const f = focusables(top); if (f.length) f[0].focus(); }
});
D.addEventListener('click', e => {
  if (e.target.closest('.scrim')) dialog.close();
  const c = e.target.closest('[data-dlg-close]');
  if (c) dialog.close(c.closest('.dlg'));
});
// copy buttons (F18): Clipboard API, fallback selects the text; "Copied" for 1.6s, announced
const copy = (text, btn) => {
  const done = () => {
    if (btn) {
      const t = btn.dataset.label || btn.textContent;
      btn.dataset.label = t;
      btn.textContent = btn.dataset.done || 'Copied';
      setTimeout(() => { btn.textContent = t; }, 1600);
    }
    live((btn && btn.dataset.done) || 'Copied');
  };
  const fallback = () => {
    const t = D.createElement('textarea');
    t.value = text; t.setAttribute('readonly', ''); t.style.cssText = 'position:fixed;opacity:0';
    D.body.appendChild(t); t.select();
    try { D.execCommand('copy'); } catch (e) {}
    t.remove(); done();
  };
  if (navigator.clipboard && W.isSecureContext) navigator.clipboard.writeText(text).then(done, fallback); else fallback();
};
W.CTS = { $, $$, esc, money, cfg, ROOT, PREVIEW: !!(W.CTS_PREVIEW || cfg.preview), url, store, session, on, emit,
  reduced, fine, index, live, eta, dialog, copy, focusables };
