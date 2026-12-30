"""What burns, what steams, and how it is set off: one function per gas. Each returns (moments, metres per cell, metres of cell 0).
Numbers in metres, seconds; heat and fuel 0 to 1 and a little more. Everything random comes from the seed."""
import numpy as np
from gas_sim import Gas


class K:
    def __init__(self, base, over): self.__dict__.update(base); self.__dict__.update(over or {})


def spans(times): return [(times[min(i + 1, len(times) - 1)] - times[max(i - 1, 0)]) / (1 if i in (0, len(times) - 1) else 2) for i in range(len(times))]


def burn(g, k, dt):
    """Burning needs heat and air: it eats the fuel from the outside of every fold, makes heat and room; heat leaves as light; what has cooled is soot."""
    T, Y, S = g.T, g.Y, g.S
    w = np.minimum(k.burn * Y / (1 + (Y / .8) ** 2) * np.clip((T - .05) / .15, 0, 1) * dt, Y); Y -= w
    old = T.copy(); T += w * k.heat; T -= dt * k.cool * (.25 * T + 1.1 * T ** 4); np.clip(T, 0, 1.15, out=T)
    S += k.soot * np.clip(old - T, 0, 1) * np.clip(1.3 - 1.6 * T, 0, 1) + .25 * w; S *= 1 - dt * k.thin
    g.v[..., 2] += k.buoy * np.clip(T, 0, 1) * dt * dt / g.h
    return w * k.swell


def rim(g, dt, far, n, r0, r1, rate=16.0, hold=.4):
    """Gas dies sooner the farther out it is, here earlier and there later, so that a cloud ends by itself before its cell does.
    far = distance from the middle, n = noise, r0 = where that begins, r1 = where it is at its strongest."""
    q = np.clip((far * (1 + .16 * n) - r0) / (r1 - r0), 0, 1); q = 1 - np.minimum(dt * rate * q * q, .5)
    for a in g._g: getattr(g, a)[:] *= q
    g.v *= (1 - np.minimum((1 - q) * hold, .3))[..., None]


def tell(g, say):
    if say: print('  t %.3f  hottest %.2f  fastest %.1f m/s' % (g.t, g.T.max(), np.abs(g.v).max() * g.h / g.dt), flush=True)


# ---------------------------------------------------------------- the thrown flame, along +x from the fist at 0
JET = dict(L=5.6, nx=258, ny=98, nz=98, v0=60.0, v1=38.0, on=0.20, r=0.145, dt=0.0020, seed=31, cool=1.5, rich=2.2, burn=6.0, swell=1.5, heat=1.1,
           buoy=11.0, rough=0.5, gust=2.2, soot=1.0, thin=1.6, reach=5.0, haste=.10, cone=.10, slow=2.6, guide=120.0,
           times=(0.03, 0.06, 0.10, 0.145, 0.195, 0.25, 0.31, 0.375, 0.445, 0.525, 0.62, 0.74))


def jet(over=None, say=False):
    k = K(JET, over); h = k.L / k.nx; at = (-h, -k.ny * h * .5, -k.nz * h * .45)
    g = Gas((k.nx, k.ny, k.nz), h, at, k.seed, walls=('x-',), scalars=('T', 'Y', 'S'))
    n1, n2, n3, n4 = g.noise(.12), g.noise(.08), g.noise(.08), g.noise(.30); W = g.curl_noise(.13) + .25 * g.curl_noise(.40)
    out = []; rr2 = g.y ** 2 + g.z ** 2; x = np.maximum(g.x, 0); sp = spans(k.times); dt = k.dt
    along = lambda n, sh: np.roll(n, int(sh) % k.nx, 2)
    while len(out) < len(k.times):
        t = g.t; dt = k.dt if t < .24 else k.dt * 1.6; g.pace(dt); v = g.v; u = dt / h
        g.blow = None
        if t < k.on:                                              # the fist: fuel and heat, unsteady in strength and in direction
            fill = 3 + int(np.ceil(k.v0 * u)); pick = lambda n: along(n, t * 14 / h)[..., :fill]     # as deep as the gas moves in a step: no gaps
            wob = .035 * np.sin(t * 95), .035 * np.sin(t * 71 + 1.3)
            m = np.clip((k.r * (1 + .14 * pick(n4)) - np.sqrt((g.y - wob[0]) ** 2 + (g.z - wob[1]) ** 2) - np.maximum(.10 - g.x[..., :fill], 0) * .7) / h + .5, 0, 1)
            sv = (k.v0 + (k.v1 - k.v0) * (t / k.on) ** .7) * (1 + .16 * np.sin(t * 210) * np.sin(t * 133)) * min(1, .5 + t / .02) * u
            g.Y[..., :fill] = np.maximum(g.Y[..., :fill], m * k.rich * np.clip(.9 + .3 * pick(n1), .3, 1.3))
            g.T[..., :fill] = np.maximum(g.T[..., :fill], m * np.clip(.72 + .28 * pick(n2), .3, 1.0))
            for c, a in enumerate((sv * (1 + .5 * k.rough * pick(n1)), sv * k.rough * pick(n2), sv * k.rough * pick(n3))): v[..., :fill, c] += m * (a - v[..., :fill, c])
            g.blow = v[..., 1, 0] * m[..., 1]
        hot = np.clip(g.T + g.Y, 0, 1)
        v += (k.gust * 60 * dt * u * hot * np.sqrt(np.clip(np.abs(v[..., 0]) / u / 12, .1, 1.5)))[..., None] * along(W, t * 9 / h)
        # the throw itself is guided: a jet that widens and slows down along its way. What tears it is left to the simulation
        head = k.reach * (1 - np.exp(-t / k.haste)) * (1 + .16 * n4[..., 60:61]); fade = 1 if t < k.on else np.exp(-(t - k.on) * 11)
        body = np.exp(-rr2 / (.13 + k.cone * x) ** 2) * np.clip((head - g.x) / .7, 0, 1)
        lead = 1 - np.exp(-k.guide * body * dt * (1 if t < k.on else .4))
        v[..., 0] += lead * (k.v0 * fade * np.exp(-x / k.slow) * body * u * (1 + .35 * along(n4, t * 12 / h)) - v[..., 0])
        rim(g, dt, np.sqrt((np.maximum(g.x - 3.7, 0) / 1.3) ** 2 + (np.maximum(np.sqrt(g.y ** 2 + (g.z - .10) ** 2) - .45, 0) / .55) ** 2), n4, .05, .95)
        g.advance(dt, burn(g, k, dt))
        if g.t >= k.times[len(out)] - dt * .5: out.append(g.moment(sp[len(out)])); tell(g, say)
    return out, h, at


# ---------------------------------------------------------------- a rolling ball of fire; the eye looks along +x
BALL = dict(L=2.34, n=130, dt=0.0025, seed=5, r=.24, on=.16, v=5.0, cool=1.3, rich=2.0, burn=7.0, swell=1.0, heat=1.1, buoy=7.0, gust=3.6, soot=1.0, thin=1.5,
            first=.022, last=.95, moments=32, bend=1.35)


def ball(over=None, say=False):
    k = K(BALL, over); n = k.n; h = k.L / n; at = (-k.L * .5, -k.L * .5, -k.L * .42)
    g = Gas((n, n, n), h, at, k.seed, scalars=('T', 'Y', 'S'))
    times = [k.first + (k.last - k.first) * (i / (k.moments - 1)) ** k.bend for i in range(k.moments)]; sp = spans(times)
    n1, n2 = g.noise(.12), g.noise(.22); W = g.curl_noise(.14) + .8 * g.curl_noise(.34); W2 = g.curl_noise(.12)
    rr = np.sqrt(g.x ** 2 + g.y ** 2 + g.z ** 2); out = []
    n3 = g.noise(.07); core = np.clip((k.r * (1 + .32 * n2 + .20 * n1 + .10 * n3) - rr) / h * .6 + .5, 0, 1); away = np.stack(np.broadcast_arrays(g.x, g.y, g.z), -1) / np.maximum(rr, h)[..., None]
    g.pace(k.dt); g.T[:] = core * np.clip(.8 + .25 * n1, .3, 1); g.Y[:] = core * k.rich * np.clip(.9 + .3 * n1, .3, 1.3)
    g.v[:] = core[..., None] * (away * k.v * (1 + .5 * n1)[..., None] + W * 2.0 + W2 * 3.0) * k.dt / h
    while len(out) < k.moments:
        t = g.t; dt = k.dt; u = dt / h
        if t < k.on:                                              # it is still being fed from the middle, in gulps
            f = np.clip((k.r * .75 * (1 + .45 * np.roll(n2, int(t * 260), 0)) - rr) / h + .5, 0, 1) * (1 - t / k.on)
            np.maximum(g.Y, f * k.rich, out=g.Y); np.maximum(g.T, f * np.clip(.8 + .25 * np.roll(n1, int(t * 300), 1), .3, 1), out=g.T)
            g.v += (f * .35)[..., None] * ((away * k.v + W * 2) * u - g.v)
        hot = np.clip(g.T + g.Y, 0, 1)
        g.v += (k.gust * 14 * dt * u * hot * np.exp(-t * 2.2))[..., None] * (np.roll(W, int(t * 120), 0) + 1.5 * np.roll(W2, -int(t * 170), 1))
        rim(g, dt, np.sqrt(g.x ** 2 + g.y ** 2 + (g.z - .12) ** 2), n2, .44, .94)
        g.advance(dt, burn(g, k, dt))
        if g.t >= times[len(out)] - dt * .5: out.append(g.moment(sp[len(out)])); (len(out) % 4 == 1) and tell(g, say)
    return out, h, at


# ---------------------------------------------------------------- a flame that meets something flat at x = 0 and runs out over it; it came along +x
SPREAD = dict(deep=.74, wide=2.66, n=142, dt=0.0022, seed=8, r=.17, on=.15, v0=21.0, v1=10.0, rough=.9, cool=1.7, rich=2.0, burn=6.5, swell=1.2, heat=1.1, buoy=10.0,
              gust=4.0, soot=1.0, thin=1.8, first=.030, last=.70, moments=16, bend=1.25)


def spread(over=None, say=False):
    k = K(SPREAD, over); h = k.wide / k.n; nx = int(k.deep / h) // 2 * 2; at = (-(nx - 1.5) * h, -k.wide * .5, -k.wide * .45)
    g = Gas((nx, k.n, k.n), h, at, k.seed, walls=('x-', 'x+'), scalars=('T', 'Y', 'S'))
    times = [k.first + (k.last - k.first) * (i / (k.moments - 1)) ** k.bend for i in range(k.moments)]; sp = spans(times)
    n1, n2, n3, n4 = g.noise(.12), g.noise(.10), g.noise(.10), g.noise(.30); W = g.curl_noise(.13) + .6 * g.curl_noise(.36); out = []
    rough2 = g.noise(.16)
    while len(out) < k.moments:
        t = g.t; dt = k.dt; g.pace(dt); u = dt / h; v = g.v; g.blow = None
        if t < k.on:
            fill = 3 + int(np.ceil(k.v0 * u)); s = lambda n: np.roll(n, int(t * 11 / h), 1)[..., :fill]
            m = np.clip((k.r * (1 + .28 * s(n4)) - np.sqrt((g.y - .05 * np.sin(t * 80)) ** 2 + (g.z - .05 * np.sin(t * 63 + 1)) ** 2)) / h + .5, 0, 1)
            sv = (k.v0 + (k.v1 - k.v0) * t / k.on) * u
            g.Y[..., :fill] = np.maximum(g.Y[..., :fill], m * k.rich * np.clip(.9 + .3 * s(n1), .3, 1.3)); g.T[..., :fill] = np.maximum(g.T[..., :fill], m * np.clip(.75 + .28 * s(n2), .3, 1))
            for c, a in enumerate((sv * (1 + .5 * k.rough * s(n1)), sv * k.rough * s(n2), sv * k.rough * s(n3))): v[..., :fill, c] += m * (a - v[..., :fill, c])
            g.blow = v[..., 1, 0] * m[..., 1]
        hot = np.clip(g.T + g.Y, 0, 1); near = np.exp(np.minimum(g.x, 0) / .05)
        v += (k.gust * 20 * dt * u * hot * np.sqrt(np.clip(np.abs(v).max(-1) / u / 8, .1, 1.5)))[..., None] * np.roll(W, int(t * 140), 1)
        v *= (1 - np.clip(dt * 9 * near * (1 + .9 * rough2), 0, .5))[..., None]          # what it runs over is rough and holds it back, here more, there less
        rim(g, dt, np.sqrt(g.y ** 2 + (g.z - .10) ** 2), n4, .62, 1.18)
        g.advance(dt, burn(g, k, dt))
        if g.t >= times[len(out)] - dt * .5: out.append(g.moment(sp[len(out)])); (len(out) % 4 == 1) and tell(g, say)
    return out, h, at


# ---------------------------------------------------------------- a standing fire on the floor z = 0, fed in a rhythm that repeats every `loop` seconds
STAND = dict(w=1.12, tall=1.56, n=86, dt=0.0040, seed=1, r=.135, v=.8, cool=2.0, rich=1.1, burn=6.0, swell=.7, heat=1.1, buoy=26.0, gust=1.1, soot=.8, thin=2.5,
             loop=.96, moments=16, run=3, more=5)


def stand(over=None, say=False):
    """More moments than the loop needs: `moments` + `more` of them, so that the end can be blended into the beginning."""
    k = K(STAND, over); h = k.w / k.n; nz = int(k.tall / h) // 2 * 2; at = (-k.w * .5, -k.w * .5, -h)
    g = Gas((k.n, k.n, nz), h, at, k.seed, walls=('z-',), scalars=('T', 'Y', 'S'))
    N = [g.noise(.13), g.noise(.13), g.noise(.10), g.noise(.17)]; W = [g.curl_noise(.12) + .7 * g.curl_noise(.30) for _ in range(2)]; ph = g.rng.random(8) * 6.283
    rr = np.sqrt(g.x ** 2 + g.y ** 2); step = k.loop / k.moments; out = []; g.pace(k.dt); w0 = 6.2832 / k.loop
    while len(out) < k.moments + k.more:
        t = g.t; dt = k.dt; u = dt / h; a = w0 * t; j = int(k.n * ((t / k.loop) % 1.0))
        mix = lambda n: np.roll(n, j, 1)[:4]                       # wanders once round the loop
        gulp = 1 + .30 * np.sin(2 * a + ph[0]) + .22 * np.sin(3 * a + ph[1]); lean = .035 * np.sin(a + ph[2]) + .02 * np.sin(2 * a + ph[3]), .035 * np.sin(a + ph[4])
        m = np.clip((k.r * (1 + .32 * mix(N[0])) - np.sqrt((g.x - lean[0]) ** 2 + (g.y - lean[1]) ** 2)) / h + .5, 0, 1)
        g.Y[:4] = np.maximum(g.Y[:4], m * k.rich * np.clip(.8 + .5 * mix(N[1]), 0, 1.4)); g.T[:4] = np.maximum(g.T[:4], m * np.clip(.7 + .3 * mix(N[2]), .3, 1))
        g.v[:4, ..., 2] += m * (k.v * gulp * u - g.v[:4, ..., 2])
        hot = np.clip(g.T + g.Y, 0, 1); q = (k.gust * 9 * dt * u * hot)[..., None]
        g.v += q * (np.cos(a + ph[5]) * np.roll(W[0], j, 0) + np.sin(a + ph[6]) * np.roll(W[1], -j, 1))
        g.v[..., 0] += .35 * np.sin(a + ph[7]) * hot * dt * u       # the air of the court is never quite still
        rim(g, dt, np.sqrt((g.x ** 2 + g.y ** 2) * 2.2 + np.maximum(g.z - .1, 0) ** 2), np.roll(N[3], j, 0), .42, 1.08, 13.0)
        g.advance(dt, burn(g, k, dt))
        if g.t >= k.run * k.loop + len(out) * step - dt * .5: out.append(g.moment(step)); (len(out) % 5 == 1) and tell(g, say)
    return out, h, at


# ---------------------------------------------------------------- steam or smoke let off at the floor; long = the line it comes from
STEAM = dict(w=2.4, tall=2.1, n=122, dt=0.0065, seed=4, r=.26, high=.30, long=.0, on=.20, v=4.5, buoy=6.5, gust=4.2, fade=.40, cool=1.1, first=.06, last=2.2, moments=32, bend=1.3)


def steam(over=None, say=False):
    k = K(STEAM, over); h = k.w / k.n; nz = int(k.tall / h) // 2 * 2; at = (-k.w * .5, -k.w * .5, -h)
    g = Gas((k.n, k.n, nz), h, at, k.seed, walls=('z-',), scalars=('T', 'S'))
    times = [k.first + (k.last - k.first) * (i / (k.moments - 1)) ** k.bend for i in range(k.moments)]; sp = spans(times)
    n1, n2, n4 = g.noise(.11), g.noise(.16), g.noise(.17); n3 = 1.7 * g.noise(.20); W = g.curl_noise(.15) + .9 * g.curl_noise(.42); W2 = g.curl_noise(.10); out = []; g.pace(k.dt)
    far = np.sqrt(g.x ** 2 + np.maximum(np.abs(g.y) - k.long, 0) ** 2); deep = int(k.high * 1.8 / h)
    while len(out) < k.moments:
        t = g.t; dt = k.dt; u = dt / h
        if t < k.on:                                              # a ragged body of steam leaves the floor, denser here, thinner there
            s = lambda n: np.roll(n, int(t * 5 / h), 0)[:deep]
            m = np.clip((1 + .5 * s(n4) - np.sqrt((far[:deep] / k.r) ** 2 + (g.z[:deep] / k.high) ** 2)) * 1.8, 0, 1) * min(1, 2 - 2 * t / k.on)
            g.S[:deep] = np.maximum(g.S[:deep], m * np.clip(.18 + .62 * s(n1), 0, 1.3)); g.T[:deep] = np.maximum(g.T[:deep], m * np.clip(.8 + .4 * s(n2), 0, 1.5))
            p = np.stack([k.v * .16 * W[:deep, ..., 0], k.v * .16 * W[:deep, ..., 1], k.v * (1 + .6 * s(n2)) * (.35 + .65 * np.clip(g.z[:deep] / k.high, 0, 1)) * np.exp(-(far[:deep] / k.r) ** 2)], -1) * u
            g.v[:deep] += (m * min(1, dt * 40))[..., None] * (p - g.v[:deep])
        d = np.clip(g.S * 3, 0, 1); q = (k.gust * 3.2 * dt * u * d * np.exp(-t * .5))[..., None]
        g.v += q * (np.roll(W, int(t * 30), 0) + .7 * np.roll(W2, -int(t * 45), 1))
        g.S *= 1 - dt * k.fade; g.S -= np.minimum(g.S, dt * .022); g.T *= 1 - dt * k.cool          # thin wisps dry up first
        g.v[..., 2] += k.buoy * g.T * dt * u
        rim(g, dt, np.sqrt(g.x ** 2 + g.y ** 2 + .62 * (g.z - .45) ** 2), np.roll(n3, int(t * 25), 0), .46, 1.12, 6.0, .1)
        g.advance(dt)
        if g.t >= times[len(out)] - dt * .5: out.append(g.moment(sp[len(out)])); (len(out) % 4 == 1) and tell(g, say)
    return out, h, at


# ---------------------------------------------------------------- one thread of smoke over a hot stone, a loop like the standing fire
THREAD = dict(w=.62, tall=1.62, n=62, dt=0.008, seed=2, r=.030, v=.45, buoy=3.4, gust=.30, fade=.5, cool=.5, loop=2.4, moments=16, run=3, more=6)


def thread(over=None, say=False):
    k = K(THREAD, over); h = k.w / k.n; nz = int(k.tall / h) // 2 * 2; at = (-k.w * .5, -k.w * .5, -h)
    g = Gas((k.n, k.n, nz), h, at, k.seed, walls=('z-',), scalars=('T', 'S')); W = [g.curl_noise(.14) + g.curl_noise(.34) for _ in range(2)]
    ph = g.rng.random(6) * 6.283; step = k.loop / k.moments; out = []; g.pace(k.dt); w0 = 6.2832 / k.loop
    while len(out) < k.moments + k.more:
        t = g.t; dt = k.dt; u = dt / h; a = w0 * t; j = int(nz * ((t / k.loop) % 1.0))
        lean = .012 * np.sin(2 * a + ph[0]) + .010 * np.sin(a + ph[1]), .012 * np.sin(3 * a + ph[2])
        m = np.exp(-((g.x - lean[0]) ** 2 + (g.y - lean[1]) ** 2) / k.r ** 2) * np.ones((4, 1, 1), np.float32)
        g.S[:4] = np.maximum(g.S[:4], m * (1 + .3 * np.sin(2 * a + ph[3]))); g.T[:4] = np.maximum(g.T[:4], m); g.v[:4, ..., 2] += m * (k.v * u - g.v[:4, ..., 2])
        rise = np.clip(g.z / .5, 0, 1); q = (k.gust * 3 * dt * u * np.clip(g.S * 4, 0, 1) * rise)[..., None]
        g.v += q * (np.cos(a + ph[4]) * np.roll(W[0], j, 0) + np.sin(a + ph[5]) * np.roll(W[1], j, 0))
        g.S *= 1 - dt * k.fade * (.5 + g.z); g.T *= 1 - dt * k.cool; g.v[..., 2] += k.buoy * g.T * dt * u
        g.advance(dt)
        if g.t >= k.run * k.loop + len(out) * step - dt * .5: out.append(g.moment(step)); (len(out) % 5 == 1) and tell(g, say)
    return out, h, at
