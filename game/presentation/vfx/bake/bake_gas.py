"""Bakes the books of burning and steaming gas in ../tex/ and the numbers that go with them in ../gas_books.gd.

    /path/to/python-with-bpy bake_gas.py [book ...] [--out=dir] [--jobs=2] [--draft]
    /path/to/python-with-bpy bake_gas.py [book ...] --sheet=dir       only coloured pictures of the books as they are, to look at

Books of the game: jet ball wisp (all three without a name). For later, only with --out: spread (a flame running out over something flat), stand (a standing
fire, 4 loops), thread (one thread of smoke, a loop). --draft: a coarse grid, a tenth of the time, only to look at; needs --out.
Everything is simulated here (gas_sim.py, gas_recipes.py), looked at (gas_draw.py) and packed; nothing is drawn by hand and no picture is read.
Each picture prints its hash: two bakes on the same machine agree bit by bit.

Fire books  R heat (vfx_blackbody), G cover, BA motion to the next moment (0.5 = none, full scale = `reach` cells)
gas_wisp    R light from the right, G light from above, B light from the left, A cover;  gas_wisp_motion: RG motion, half size
gas_thread  R light, G cover, BA motion"""
import json, os, re, subprocess, sys, time
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__)); TEX = os.path.join(HERE, '..', 'tex'); TABLE = os.path.join(HERE, '..', 'gas_books.gd')
BOOKS = ['jet', 'ball', 'wisp']
LATER = ['spread', 'stand', 'thread']
ANGLES = [90, 60, 35]


def ease(x, a, b): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def tops(times, hot, cold, t0, t1): return [hot + (cold - hot) * ease(t, t0, t1) for t in times]


def burning(cells, box):
    """Square metres that shine in each moment, each counted by how brightly it does."""
    import gas_draw as D
    A = (box[1] - box[0]) * (box[3] - box[2]); return [float((D.blackbody(c[..., 0])[..., 1] * c[..., 1]).mean() * A) for c in cells]


def curve(v, times, total, n=16): return [round(float(x), 3) for x in np.interp(np.linspace(0, total, n), times, v)]


def fire_cells(D, moments, h, at, angle, box, size, top, contrast=.9, loop=0, floor=False, peaks=None, **kw):
    raw = [D.fire(m, h, at, angle, box, size, **kw) for m in moments]
    if loop: raw = D.close(raw, loop)
    out = []; used = []
    for i, c in enumerate(raw):
        q = D.plain(c); p = peaks[i] if peaks else D.hottest(q); used.append(p)
        q = D.grade(q, top[i], contrast, sig=size[1] / 16 if size[0] > size[1] else size[0] / 16, peak=p); q[..., 1] = D.fence(q[..., 1], q[..., 0] / top[i], floor=floor); q[..., 3:] *= q[..., 1:2]; out.append(q)
    mv = D.motions(out, lambda c: c[..., 1] * (.35 + c[..., 0]), lambda c: c[..., 1], loop=bool(loop))
    return [np.concatenate([D.fill(c[..., :1], c[..., 1]), c[..., 1:2], m], -1) for c, m in zip(out, mv)], used


def scaled(cells, reach):
    out = []
    for c in cells: c = c.copy(); c[..., 2:] = np.clip(c[..., 2:] / reach, -1, 1) * .5 + .5; out.append(c)
    return out


def reach_of(cells):
    """full scale of the motion: what 99.7 % of the covered pixels stay below"""
    v = np.concatenate([np.abs(c[..., 2:]).max(-1)[c[..., 1] > .1] for c in cells]); return round(float(np.percentile(v, 99.7)) + .005, 2)


def book_jet(R, D, out, over):
    m, h, at = R.jet(over, True); times = [x['t'] for x in m]; top = tops(times, .97, .60, .36, .74); cells = []; info = []; peaks = None
    for a in ANGLES:
        s, c = np.sin(np.radians(a)), np.cos(np.radians(a)); box = [round(-.10 * s - .98 * c, 3), round(5.10 * s + .98 * c, 3), -.92, 1.12]
        q, p = fire_cells(D, m, h, at, a, box, (256, 80), top, peaks=peaks); peaks = peaks or p; cells += q; info.append(box); print('  seen from', a, flush=True)
        if a == 90: glow = burning(q, box)
    r = reach_of(cells); D.save(D.pack(scaled(cells, r), 4, 9, (.4, 0, .5, .5)), out + 'gas_jet.png')
    return dict(reach=r, clock=[round(t, 3) for t in times], boxes=info, glow=glow)


def book_ball(R, D, out, over):
    cells = []; box = [-1.08, 1.08, -.94, 1.22]; glow = 0
    for seed in (5, 16):
        m, h, at = R.ball(dict(over, seed=seed), True); times = [x['t'] for x in m]
        q, _ = fire_cells(D, m, h, at, 0, box, (128, 128), tops(times, .97, .58, .42, .95)); cells += q; glow = glow + np.array(burning(q, box)) / 2
    r = reach_of(cells); D.save(D.pack(scaled(cells, r), 8, 8, (.4, 0, .5, .5)), out + 'gas_ball.png')
    return dict(reach=r, clock=[round(t, 3) for t in times], boxes=[box], glow=list(glow))


def book_spread(R, D, out, over):
    m, h, at = R.spread(over, True); times = [x['t'] for x in m]; top = tops(times, .97, .58, .32, .70); cells = []
    boxes = [[-1.25, 1.25, -1.13, 1.37], [-1.20, .42, -1.13, 1.37]]; peaks = None
    for a, box in zip((0, 70), boxes):
        q, p = fire_cells(D, m, h, at, a, box, (128, 128), top, peaks=peaks); peaks = peaks or p; cells += q
        if a == 0: glow = burning(q, box)
    r = reach_of(cells); D.save(D.pack(scaled(cells, r), 8, 4, (.4, 0, .5, .5)), out + 'gas_spread.png')
    return dict(reach=r, clock=[round(t, 3) for t in times], boxes=boxes, glow=glow)


def book_stand(R, D, out, over):
    cells = []; box = [-.53, .53, -.06, 1.26]; glow = 0; n = R.STAND['moments']
    for seed in (1, 2, 3, 4):
        m, h, at = R.stand(dict(over, seed=seed), True)
        q, _ = fire_cells(D, m, h, at, 90, box, (128, 128), [.96] * n, loop=n); cells += q; glow = glow + np.array(burning(q, box)) / 4
    r = reach_of(cells); D.save(D.pack(scaled(cells, r), 8, 8, (.4, 0, .5, .5)), out + 'gas_stand.png')
    s = R.STAND['loop'] / n; return dict(reach=r, clock=[round(i * s, 3) for i in range(n + 1)], boxes=[box], glow=list(glow) + [glow[0]])


def smoke_cells(D, raw, size, loop=False, floor=True):
    raw = [c * (D.fence(c[..., 0], None, floor=floor, soft=True) / np.maximum(c[..., 0], 1e-4))[..., None] for c in raw]
    mv = D.motions(raw, lambda c: np.sqrt(c[..., 0]), lambda c: c[..., 0], loop=loop)
    return [(np.concatenate([D.fill(c[..., 1:4] / np.maximum(c[..., :1], 1e-4), c[..., 0]), c[..., :1]], -1), m) for c, m in zip(raw, mv)]


def book_wisp(R, D, out, over):
    cells = []; box = [-1.1, 1.1, -.05, 1.90]
    for kw in (dict(seed=4), dict(seed=9, long=.42, r=.17)):
        m, h, at = R.steam(dict(over, **kw), True); times = [x['t'] for x in m]
        cells += smoke_cells(D, [D.steam(x, h, at, 0, box, (128, 128)) for x in m], (128, 128))
    r = round(float(np.percentile(np.concatenate([np.abs(m).max(-1)[c[..., 3] > .05] for c, m in cells]), 99.7)) + .005, 2)
    D.save(D.pack([c for c, _ in cells], 8, 8, (.5, .5, .5, 0)), out + 'gas_wisp.png')
    half = [np.concatenate([np.clip(m / r, -1, 1) * .5 + .5, np.zeros_like(m[..., :1])], -1).reshape(64, 2, 64, 2, 3).mean((1, 3)) for _, m in cells]
    D.save(D.pack(half, 8, 8, (.5, .5, 0)), out + 'gas_wisp_motion.png')
    return dict(reach=r, clock=[round(t, 3) for t in times], boxes=[box], glow=[float(c[..., 3].mean()) for c, _ in cells[:32]])


def book_thread(R, D, out, over):
    n = R.THREAD['moments']; m, h, at = R.thread(over, True); box = [-.29, .29, -.02, 1.52]
    raw = D.close([D.steam(x, h, at, 0, box, (64, 256), thick=30, thin=.005) for x in m], n); cells = []
    q = smoke_cells(D, raw, (64, 256), loop=True); r = round(float(np.percentile(np.concatenate([np.abs(v).max(-1)[c[..., 3] > .05] for c, v in q]), 99.7)) + .005, 2)
    for c, v in q: cells.append(np.concatenate([c[..., :2].mean(-1, keepdims=True), c[..., 3:], np.clip(v / r, -1, 1) * .5 + .5], -1))
    D.save(D.pack(cells, 16, 1, (.5, 0, .5, .5)), out + 'gas_thread.png'); s = R.THREAD['loop'] / n
    g = [float(c[..., 1].mean()) for c in cells]; return dict(reach=r, clock=[round(i * s, 3) for i in range(n + 1)], boxes=[box], glow=g + g[:1])


DRAFT = dict(jet=dict(nx=146, ny=58, nz=58, dt=.003), ball=dict(n=66, dt=.004), spread=dict(n=82, dt=.0032), stand=dict(n=50, dt=.006), wisp=dict(n=66, dt=.01), thread=dict(n=46, dt=.011))


def one(name, out, draft):
    import gas_recipes as R, gas_draw as D
    t = time.time(); info = globals()['book_' + name](R, D, out, DRAFT[name] if draft else {})
    total = info['clock'][-1]; peak = max(info['glow']); info.update(seconds=total, peak=round(peak, 3), glow=curve(np.array(info['glow']) / peak, info['clock'], total))
    json.dump(info, open(out + 'gas_%s.json' % name, 'w')); print('%s: %d s' % (name, time.time() - t), flush=True)


def note(names, out):
    """the baked numbers go into gas_books.gd, between its two marks"""
    s = open(TABLE).read(); a, b = s.index('# baked >>>'), s.index('# <<< baked'); old = dict(re.findall(r'^\t"(\w+)": (\{.*\}),$', s[a:b], re.M))
    for n in names:
        i = json.load(open(out + 'gas_%s.json' % n))
        old[n] = json.dumps({k: i[k] for k in ('reach', 'seconds', 'peak', 'clock', 'boxes', 'glow')})
    open(TABLE, 'w').write(s[:a] + '# baked >>> (written by bake/bake_gas.py, not by hand)\nconst BAKED: Dictionary = {\n' + ''.join('\t"%s": %s,\n' % (n, old[n]) for n in BOOKS if n in old) + '}\n' + s[b:])


def sheets(names, out, to):
    """What the books look like, coloured as in the game, one JPEG below 400 kB each: for people, not for the game."""
    import gas_draw as D
    from PIL import Image
    os.makedirs(to, exist_ok=True)
    for n in names:
        a = np.asarray(Image.open(out + 'gas_%s.png' % n)).astype(np.float32) / 255
        if n == 'wisp': c = a[..., 3:]; im = D.look_steam(np.concatenate([c, a[..., :1] * c, a[..., 1:2] * c, a[..., 2:3] * c], -1))
        elif n == 'thread': c = a[..., 1:2]; im = D.srgb(np.array((.10, .11, .13)) * (1 - c) + a[..., :1] * np.array((.62, .60, .58)) * c)
        else: im = D.look(a)
        pic = Image.fromarray((im * 255).astype(np.uint8)); q = 90
        while True:
            pic.save(to + 'gas_%s.jpg' % n, quality=q)
            if os.path.getsize(to + 'gas_%s.jpg' % n) < 390000: break
            q -= 4


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if not a.startswith('--')]; opt = dict((a[2:].split('=') + ['1'])[:2] for a in sys.argv[1:] if a.startswith('--'))
    out = os.path.join(os.path.abspath(opt.get('out', TEX)), ''); os.makedirs(out, exist_ok=True); draft = 'draft' in opt
    if draft and 'out' not in opt: sys.exit('--draft needs --out: drafts are not for the game')
    if set(args) - set(BOOKS + LATER) or (set(args) & set(LATER) and 'out' not in opt): sys.exit('books: %s; with --out also %s' % (' '.join(BOOKS), ' '.join(LATER)))
    if 'one' in opt: one(opt['one'], out, draft); sys.stdout.flush(); os._exit(0)              # the solver complains when it is taken down in order
    names = args or BOOKS
    if 'sheet' in opt: sheets(names, out, os.path.join(os.path.abspath(opt['sheet']), '')); sys.exit()
    jobs = int(opt.get('jobs', 2)); left = list(names); run = {}
    while left or run:
        while left and len(run) < jobs:
            n = left.pop(0); env = dict(os.environ, OMP_NUM_THREADS=str(max(1, (os.cpu_count() or 4) // jobs)), PYTHONDONTWRITEBYTECODE='1')
            run[n] = subprocess.Popen([sys.executable, __file__, '--one=' + n, '--out=' + out] + (['--draft'] if draft else []), env=env)
        for n in list(run):
            if run[n].poll() is not None:
                if run.pop(n).returncode: sys.exit('%s failed' % n)
        time.sleep(.5)
    if 'out' not in opt:
        note(names, out)
        for n in names: os.remove(out + 'gas_%s.json' % n)
