// 55-recent: recently viewed (F15). CTS.recent = {push, list, render}; the last 8 handles in localStorage 'cts-seen'
// through CTS.store (try/catch + in-memory fallback). Cards come from the search index rows. Owner: WP1 product.
const C = window.CTS, K = 'cts-seen', esc = C.esc;
const list = () => [].concat(C.store.get(K, [])).filter(String);
const push = h => { if (h) C.store.set(K, [h].concat(list().filter(x => x !== h)).slice(0, 8)); };
// index images are 120px; the strip shows them at up to 180px, so ask the CDN for 360. `fc` is the §5 frame class
// (packshot, crop-x, crop-y) that 15-card.css styles, so packshots sit on --card and baked bars stay out of the frame.
const card = r => '<li><a class="card__link" href="' + esc(C.url(r.u)) + '"><span class="card__media ' + esc(r.fc || '')
  + '"><img src="' + esc(C.url(String(r.i || '').replace(/([?&]width=)\d+/, '$1360'))) + '" alt="' + esc(r.n) + '" loading="lazy"></span>'
  + '<span class="card__name">' + esc(r.n) + '</span><span class="card__price">' + C.money(r.p) + '</span></a></li>';
// render(container, {exclude, max, title}) -> Promise<number of cards>; the container stays hidden when empty
const render = async (el, o = {}) => {
  if (!el) return 0;
  el.hidden = true;
  const hs = list().filter(h => h !== o.exclude);
  if (!hs[0]) return 0;
  const rows = (await C.index()) || [], t = o.title == null ? 'recently viewed' : o.title;
  const items = hs.map(h => rows.find(r => r && r.h === h)).filter(Boolean).slice(0, o.max || 8);
  if (!items[0]) return 0;
  el.innerHTML = (t ? '<h2>' + esc(t) + '</h2>' : '') + '<ul class="pdp-rv">' + items.map(card).join('') + '</ul>';
  el.hidden = false;
  return items.length;
};
C.recent = { push, list, render };
// on a product page: show what came before, then remember this one
const f = C.$('#atc-form'), h = f && f.dataset.h;
if (h) { render(C.$('#pdp-rv'), { exclude: h }); push(h); }
