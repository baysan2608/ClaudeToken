// 10-shell: compact bar, mega panels, phone menu, search forms, copy buttons, ETA fill, image fades. Owner: foundation.
const C = window.CTS, { $, $$, url, dialog } = C, H = document.documentElement;
// estimated delivery in every [data-eta] (no-JS text stays "2–5 days with Posten")
const etaText = C.eta().text;
$$('[data-eta]').forEach(el => { el.textContent = etaText; });
// desktop compact bar: in after 160px, out below 120px (hysteresis); inert while hidden
const cbar = $('.cbar');
let cbarOn = false, ticking = false;
const setBar = () => {
  ticking = false;
  const y = window.scrollY, want = innerWidth >= 1024 && (cbarOn ? y > 120 : y > 160);
  if (want === cbarOn || !cbar) return;
  cbarOn = want;
  H.classList.toggle('cbar-on', want);
  cbar.inert = !want;
  cbar.setAttribute('aria-hidden', String(!want));
  if (want) closeMega();
};
addEventListener('scroll', () => { if (!ticking) { ticking = true; requestAnimationFrame(setBar); } }, { passive: true });
addEventListener('resize', setBar);
setBar();
// mega panels: hover with 150ms intent, click/Enter on the toggle, Esc returns focus
let megaTimer;
const panel = btn => btn && document.getElementById(btn.getAttribute('aria-controls'));
function closeMega(focusBtn) {
  $$('.mega-toggle[aria-expanded=true]').forEach(b => {
    b.setAttribute('aria-expanded', 'false');
    const p = document.getElementById(b.getAttribute('aria-controls')); if (p) p.hidden = true;
    if (focusBtn) b.focus();
  });
}
const openMega = btn => {
  if (btn.getAttribute('aria-expanded') === 'true') return;
  closeMega();
  btn.setAttribute('aria-expanded', 'true');
  panel(btn).hidden = false;
};
$$('.has-mega').forEach(li => {
  const btn = $('.mega-toggle', li), p = panel(btn);
  btn.addEventListener('click', () => (btn.getAttribute('aria-expanded') === 'true' ? closeMega() : openMega(btn)));
  if (!C.fine()) return;
  const enter = () => { clearTimeout(megaTimer); megaTimer = setTimeout(() => openMega(btn), 150); };
  const leave = () => { clearTimeout(megaTimer); megaTimer = setTimeout(() => { if (btn.getAttribute('aria-expanded') === 'true') closeMega(); }, 200); };
  [li, p].forEach(el => { el.addEventListener('mouseenter', enter); el.addEventListener('mouseleave', leave); });
});
$$('.hdr__nav li:not(.has-mega)').forEach(li => li.addEventListener('mouseenter', () => { clearTimeout(megaTimer); closeMega(); }));
document.addEventListener('keydown', e => { if (e.key === 'Escape' && $('.mega-toggle[aria-expanded=true]')) closeMega(true); });
document.addEventListener('click', e => { if (!e.target.closest('.has-mega,.mega')) closeMega(); });
// phone menu
const menu = $('#menu');
$$('[data-open-menu]').forEach(b => b.addEventListener('click', () => { dialog.open(menu, b); b.setAttribute('aria-expanded', 'true'); }));
C.on('dialog', d => { if (d.el === menu && !d.open) $$('[data-open-menu]').forEach(b => b.setAttribute('aria-expanded', 'false')); });
$$('.menu__exp>button').forEach(b => b.addEventListener('click', () => {
  const open = b.getAttribute('aria-expanded') !== 'true';
  b.setAttribute('aria-expanded', String(open));
  document.getElementById(b.getAttribute('aria-controls')).hidden = !open;
}));
// search forms anywhere: go to /search/#q-term (plain hash survives the preview)
document.addEventListener('submit', e => {
  const f = e.target.closest('[data-search-form]');
  if (!f) return;
  e.preventDefault();
  const q = (f.querySelector('input[type=search]').value || '').trim();
  if (!q) return;
  const href = url('/search/') + '#q-' + encodeURIComponent(q.toLowerCase().replace(/\s+/g, '-'));
  if (location.href.split('#')[0] === new URL(href, location.href).href.split('#')[0]) { location.hash = href.split('#')[1]; dialog.close(); }
  else location.href = href;
});
// find my size links open the sheet where the page has one (size module), else follow the link
document.addEventListener('click', e => {
  const a = e.target.closest('[data-open-size]');
  if (!a || !C.size || !C.size.available()) return;
  e.preventDefault();
  if (a.closest('#menu')) dialog.close($('#menu'));
  C.size.open({ opener: a });
});
// copy buttons
document.addEventListener('click', e => {
  const b = e.target.closest('[data-copy]');
  if (b) { e.preventDefault(); C.copy(b.dataset.copy, b); }
});
// preview: forms that would post to the live shop say so instead
if (C.PREVIEW) $$('form[data-live-form]').forEach(f => f.addEventListener('submit', e => {
  e.preventDefault();
  C.live('Sign-up opens on the live shop.');
}));
// late images fade from .6 to 1 (never from 0; the hero never animates)
$$('img[loading=lazy]').forEach(img => {
  if (img.complete) return;
  img.classList.add('fade');
  const done = () => img.classList.add('in');
  img.addEventListener('load', done, { once: true });
  img.addEventListener('error', done, { once: true });
});
