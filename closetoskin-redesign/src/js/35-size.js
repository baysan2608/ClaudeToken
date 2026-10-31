// 35-size: the find-my-size sheet (§2.7, F5). CTS.size = {available(), open({opener, onUse})}. Owner: WP4 search + size.
// [Use M] calls onUse("M") when the opener gave one; otherwise it checks input[name=size][value=M] in #atc-form (PDP) or
// [data-size-target] (finder), fires its change event, scrolls it into view and focuses it. It always emits 'size'.
// Each country's size chips are rendered by cts/size.py ([data-size-g], one radio group per country); the copy sits in
// data-ok / data-x on .size-t.
const C = window.CTS, { $, $$, dialog } = C, S = $('#size-sheet');
let cb;
C.size = {
  available: () => !!S,
  // a second open() while the sheet is up (two handlers on one link) must not drop the first caller's onUse.
  // An opener inside a dialog that is closing (the search overlay) cannot take focus back: use the active element instead
  open(o = {}) {
    if (!S || dialog.isOpen(S)) return;
    cb = o.onUse;
    dialog.open(S, o.opener && o.opener.closest('.dlg:not(.open)') ? null : o.opener);
  },
};
if (S) {
  const t = $('.size-t', S), n = $('.size-n', S), b = $('[data-size-use]', S), m = $('.size-mail', S);
  const show = (txt, note, s) => {
    t.textContent = txt;
    n.textContent = note;
    n.hidden = !note;
    b.hidden = !s;
    m.hidden = !txt || s;
    b.textContent = 'Use ' + (b.value = s);
  };
  S.addEventListener('change', e => {
    const x = e.target, s = x.value;
    if (x.name === 'size-c') {
      $$('[data-size-g]', S).forEach(g => { g.hidden = g.dataset.sizeG !== s; $$(':checked', g).forEach(c => { c.checked = false; }); });
      show('', '', '');
    } else if (/^[SML]$/.test(s)) show(t.dataset.ok + s, x.dataset.n, s);
    else show(t.dataset.x.replace('%s', s), '', '');
  });
  b.addEventListener('click', () => {
    const s = b.value, f = cb, a = $('#atc-form,[data-size-target]'), r = a && $('input[name=size][value="' + s + '"]', a);
    dialog.close(S);
    if (f) f(s);
    else if (r) {
      r.checked = true;
      r.dispatchEvent(new Event('change', { bubbles: true }));
      (r.closest('fieldset') || r.parentNode).scrollIntoView({ block: 'center', behavior: C.reduced() ? 'auto' : 'smooth' });
      r.focus({ preventScroll: true });
    }
    C.emit('size', { size: s });
  });
}
