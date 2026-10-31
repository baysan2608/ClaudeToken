"""Find-my-size sheet (§2.7, F5). Owner: WP4 search + size. Behaviour: src/js/35-size.js, styles: src/css/75-size.css.

Rendered only on pages built with shell.page(size=True) (underwear pages, home, guide); never on bags or jewellery.
Her chart is data.SIZE_CHART_FULL. Every country gets its own group of size chips ([data-size-g], radio name size-u<k>,
all but Norway hidden; 35-size.js shows the chosen one). Ranges are split into their end points (US "2–4", "4–6" -> 2, 4, 6) and a value that
sits in two columns goes to the size we make, with a note ("US 4 sits between XS and S on our chart; S is the closest.").
"""
from .data import SIZE_COLS, SIZE_CHART_FULL
from .shell import ICONS, bf, copy_email, e

MAKE = ("S", "M", "L")


def row_map(country, values):
    """[[chip label, size, note]] for one country, in chart order."""
    cols = {}
    for i, v in enumerate(values):
        for x in v.replace("–", "-").split("-"):
            cols.setdefault(x.strip(), []).append(i)
    out = []
    for label, idx in cols.items():
        pick = next((i for i in idx if SIZE_COLS[i] in MAKE), idx[0])
        note = ""
        if len(idx) > 1:
            a, b = SIZE_COLS[idx[0]], SIZE_COLS[idx[-1]]
            note = f"{country} {label} sits between {a} and {b} on our chart; {SIZE_COLS[pick]} is the closest."
        out.append([label, SIZE_COLS[pick], note])
    return out


def _chips(k, country, m):
    """One radio group per country (its own name): with a single shared name the browser makes the first radio of the
    group the Tab stop, and that one sits in a hidden row, so Tab would skip the visible sizes."""
    note = lambda n: f' data-n="{e(n)}"' if n else ""
    chips = "".join(f'<input class="vh" type="radio" name="size-u{k}" id="size-u{k}-{i}" value="{s}"{note(n)}>'
                    f'<label class="chip" for="size-u{k}-{i}">{e(v)}</label>' for i, (v, s, n) in enumerate(m))
    return f'<div class="chips" data-size-g="{country}"{" hidden" if k else ""}>{chips}</div>'


def table():
    """Her full chart: 10 rows (header + 9) x 6 columns, header on taupe; S, M and L bold. The scroll wrapper is a
    focusable, labelled region: keyboard users can scroll it, and it is the sheet's last tab stop, so the dialog's
    focus trap (which wraps from the last focusable) never lets Tab out of a radio group."""
    head = "".join(f'<th scope="col">{s}</th>' for s in SIZE_COLS)
    body = "".join(f'<tr><th scope="row">{c}</th>' + "".join(f"<td>{v}</td>" for v in vals) + "</tr>" for c, vals in SIZE_CHART_FULL)
    return (f'<div class="size-chart wm">{bf("bf bf--wm")}<div class="tbl-wrap" tabindex="0" role="region" aria-label="size chart">'
            f'<table class="tbl size-tbl">'
            f'<caption>we make S, M and L</caption><thead><tr><th scope="col">country</th>{head}</tr></thead>'
            f'<tbody>{body}</tbody></table></div></div>')


def sheet():
    maps = [(c, row_map(c, v)) for c, v in SIZE_CHART_FULL]
    countries = "".join(f'<input class="vh" type="radio" name="size-c" id="size-c{i}" value="{c}"{" checked" if i == 0 else ""}>'
                        f'<label class="chip" for="size-c{i}">{c}</label>' for i, (c, m) in enumerate(maps))
    groups = "".join(_chips(k, c, m) for k, (c, m) in enumerate(maps))
    ok, xs = "Your size is ", "That's %s on our chart. We make S, M and L — write to us and we'll help you choose."
    return f'''<div class="dlg dlg--sheet size" id="size-sheet" role="dialog" aria-modal="true" aria-labelledby="size-h" hidden>
<div class="dlg__head"><h2 id="size-h">find my size</h2><button class="icon-btn" type="button" data-dlg-close aria-label="Close find my size">{ICONS["close"]}</button></div>
<div class="dlg__body">
<fieldset class="size-fs"><legend>Where do you usually shop?</legend><div class="chips">{countries}</div></fieldset>
<fieldset class="size-fs"><legend>Your usual size there</legend>{groups}</fieldset>
<div class="size-out"><div aria-live="polite"><p class="size-t" data-ok="{ok}" data-x="{e(xs)}"></p><p class="size-n small" hidden></p></div>
<button class="btn" type="button" data-size-use hidden></button><p class="size-mail" hidden>{copy_email()}</p></div>
<p class="size-foot small">Sizes converted from our size chart. Exchange your size within 14 days.</p>
{table()}
</div></div>'''
