#!/usr/bin/env python3
"""A film of the game as it is today: scenes the game plays by itself, chosen seconds of them drawn, cut together with the
sound the game made, its own music, and captions in its own type. What is shown stands in film.json.

  tools/film/make_film.py draw [scene ...]        pictures and sound into build/film/<scene>/ (30 a second; without a graphics
                                                  card about 3 s of work each). Scenes that are there already are left alone.
  tools/film/make_film.py cut build/film/film.mp4

film.json (another one: FILM=<file>)
            scenes: play   what --autoplay gets (game/actors/autoplay.gd), args: more words for the game
                    stage  or a script of game/tests or game/dev with its scenario and cue (impact_stage.gd)
                    pages  or the way through the menus (render_hud_screenshot.gd --take=reel), args: more words for it
            film:   scene, s [from, to] in seconds of that scene, caption, small (a second line), high (up in the corner, where the game's own words stand below), hard (cut, do not blend),
                    sounds [[file in game/assets/audio, second, dB]] for a stage, which makes none itself
            end:    seconds, still (scene, second), title, lines"""
import json, os, shutil, signal, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT, AUDIO = ROOT + '/build/film', ROOT + '/game/assets/audio'
BOLD, PLAIN = ROOT + '/game/assets/fonts/quarter_bold.ttf', ROOT + '/game/assets/fonts/quarter_regular.ttf'
SPEC = json.load(open(os.environ.get('FILM', HERE + '/film.json')))
W, H = SPEC['size']
FPS, BLEND = 30, 6                               # pictures a second; pictures of a blend from scene to scene


def ff(*a):
    subprocess.run(['ffmpeg', '-v', 'error', '-y', *map(str, a)], check=True)


def windows(name):
    return [s['s'] for s in SPEC['film'] if s['scene'] == name] + ([[SPEC['end']['still'][1]] * 2] if SPEC['end']['still'][0] == name else [])


def watch(cmd, d, log, last):
    """Runs the game. Now and then the software driver hangs at the very end: once the picture of second `last` is there and
    nothing has been written for half a minute, the run is ended. Says whether the run came to its end."""
    p = subprocess.Popen(cmd, stdout=log, stderr=subprocess.STDOUT, env=dict(os.environ, FOURFOLD_USERDATA=d + '/user'), start_new_session=True)
    t0, seen, still, there = time.time(), 0, time.time(), False
    while p.poll() is None and time.time() - t0 < 5400:
        time.sleep(2)
        got = [float(f[:-4].rsplit('_', 1)[1]) for f in os.listdir(d) if f.endswith('.jpg')]
        if len(got) != seen:
            seen, still = len(got), time.time()
            there = max(got) > last - 0.1
        if there and time.time() - still > 30:
            break
    if p.poll() is None:
        os.killpg(p.pid, signal.SIGKILL)
        p.wait()
    return there or p.returncode == 0


def draw(name):
    sc, d = SPEC['scenes'][name], '%s/%s' % (OUT, name)
    if os.path.exists(d + '/done') or not windows(name):         # drawn already, or no second of it is in the film
        return
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(d + '/user/godot/app_userdata/Fourfold')
    open(d + '/user/godot/app_userdata/Fourfold/settings.cfg', 'w').write('[sound]\nmusic_volume=0.0\nsfx_volume=0.9\n')
    win = sorted(windows(name))
    cmd = [ROOT + '/tools/scripts/godot.sh', '--render', '--resolution', '%dx%d' % (W, H)]
    if 'stage' in sc:
        cmd += ['--fixed-fps', '60', '-s', sc['stage'], '--', '--scenario=' + sc['scenario'], '--cues=' + sc['cue'],
                '--film=%.2f' % win[-1][1], '--out=' + d]
    elif 'pages' in sc:
        cmd += ['--fixed-fps', str(FPS), '-s', 'res://tests/ui/render_hud_screenshot.gd', '--', '--take=' + sc['pages'], '--device=film', '--tier=2',
                '--until=%.2f' % (win[-1][1] + 0.1), '--out=' + d, *sc.get('args', '').split()]
    else:
        cmd += ['--fixed-fps', str(FPS), '--write-movie', d + '/run.avi', '--', '--autoplay=%s:%.1f' % (sc['play'], win[-1][1] + 0.1),
                '--quality=2', '--msaa=4', '--film=' + ','.join('%.3f-%.3f' % (a, b + 0.05) for a, b in win), '--shots=%s,1' % d, *sc.get('args', '').split()]
    with open(d + '/log.txt', 'w') as log:
        whole = watch(cmd, d, log, win[-1][1])
    n = len([f for f in os.listdir(d) if f.endswith('.jpg')])
    if n and whole:
        open(d + '/done', 'w').write(str(n))
    print('%s: %d pictures%s' % (name, n, '' if whole else ', BROKEN OFF: see log.txt'), flush=True)


def pictures(name, a, b):
    """(second, file) of every picture of a scene between two moments; the second stands in the name, t_005.200.jpg or cue_0.40.jpg"""
    d = '%s/%s/' % (OUT, name)
    all_ = sorted((float(f[:-4].rsplit('_', 1)[1]), d + f) for f in os.listdir(d) if f.endswith('.jpg'))
    return [f for t, f in all_ if a - 0.01 <= t < b - 0.01] or [min(all_, key=lambda x: abs(x[0] - a))[1]]


def text(s, font, size, color, x, y, more=''):
    return "drawtext=fontfile=%s:text='%s':fontsize=%d:fontcolor=%s:x=%s:y=%s%s" % (font, s.replace(':', '\\:').replace("'", '').replace('%', '\\%'), size, color, x, y, more)


def second(f):
    return float(f[:-4].rsplit('_', 1)[1])


def heard(name, first):
    """The second of a scene's recording in which a picture of it was taken. That is not the second in its name: the recording goes by
    the clock on the wall, and in slow motion the game does not. So the picture is looked for among those of the recording."""
    small = ['-vf', 'scale=64:27,format=gray', '-f', 'rawvideo', '-']
    it, all_ = (subprocess.run(['ffmpeg', '-v', 'error', '-i', f, '-fps_mode', 'passthrough', *small], capture_output=True, check=True).stdout
                for f in (first, '%s/%s/run.avi' % (OUT, name)))
    n = len(it)
    return min(range(len(all_) // n), key=lambda i: sum(abs(x - y) for x, y in zip(all_[i * n:i * n + n], it))) / FPS


def part(k):
    s, d = SPEC['film'][k], '%s/cut/%02d' % (OUT, k)
    a, b = s['s']
    pics = pictures(s['scene'], a, b)
    shutil.rmtree(d, ignore_errors=True)
    os.makedirs(d)
    for i, f in enumerate(pics):
        os.symlink(f, '%s/%04d.jpg' % (d, i))
    n = len(pics)
    dur, enc = n / FPS, ['-c:v', 'libx264', '-preset', 'veryfast', '-crf', 14, '-pix_fmt', 'yuv420p', d + '.mp4']
    seq = ['-framerate', FPS, '-i', d + '/%04d.jpg']
    if s.get('caption'):
        t0, up, t1 = (0.15, 0.3, dur - 0.45) if n > 36 else (0.02, 0.12, dur - 0.25)
        look = ":shadowcolor=black@0.65:shadowx=2:shadowy=2:alpha='if(lt(t,%.2f),0,if(lt(t,%.2f),(t-%.2f)/%.2f,if(lt(t,%.2f),1,max(0,1-(t-%.2f)/0.25))))'" % (t0, t0 + up, t0, up, t1, t1)
        y = (40, 80) if s.get('high') else ('h-86' if s.get('small') else 'h-64', 'h-46')
        lines = [text(s['caption'], BOLD, 34, '0xF2EBDD', 40, y[0], look)]
        if s.get('small'):
            lines.append(text(s['small'], PLAIN, 22, '0xF0E6D2', 41, y[1], look))
        # a soft dark corner under the words
        shade = "color=black:s=%dx190:r=%d,format=yuva420p,geq=lum=16:cb=128:cr=128:a='175*pow(Y/H,1.5)*clip(1.25-1.9*X/W,0,1)'" % (W, FPS)
        ff(*seq, '-f', 'lavfi', '-i', shade, '-frames:v', n, '-filter_complex', '[0]setsar=1[p];[p][1]overlay=0:H-h,' + ','.join(lines), *enc)
    else:
        ff(*seq, '-frames:v', n, '-vf', 'setsar=1', *enc)
    wav = ['-ar', 48000, '-ac', 2, d + '.wav']
    if s.get('sounds'):
        mix = ['[%d]aformat=sample_rates=48000:channel_layouts=stereo,adelay=%d:all=1,volume=%sdB[s%d]' % (i, t * 1000, db, i) for i, (_f, t, db) in enumerate(s['sounds'])]
        mix.append(''.join('[s%d]' % i for i in range(len(mix))) + 'amix=inputs=%d:normalize=0,apad=whole_dur=%.4f,atrim=0:%.4f[o]' % (len(mix), dur, dur))
        ff(*sum((['-i', '%s/%s.wav' % (AUDIO, f)] for f, _t, _db in s['sounds']), []), '-filter_complex', ';'.join(mix), '-map', '[o]', *wav)
    else:
        ff('-ss', '%.4f' % heard(s['scene'], pics[0]), '-t', dur, '-i', '%s/%s/run.avi' % (OUT, s['scene']), '-vn', '-af', 'apad=whole_dur=%.4f' % dur, *wav)
    return d, n


def end():
    e, d = SPEC['end'], OUT + '/cut/end'
    n, y = int(e['seconds'] * FPS), 170 if len(e['lines']) <= 4 else 118
    vf = ['gblur=sigma=14', 'eq=brightness=-0.20:saturation=0.7', 'setsar=1', text(e['title'], BOLD, 52, '0xF2EBDD', '(w-tw)/2', y)]
    vf += [text(t, PLAIN, 25, '0xE2D6BE', '(w-tw)/2', y + 92 + i * 42) for i, t in enumerate(e['lines'])]
    ff('-loop', 1, '-framerate', FPS, '-i', pictures(*e['still'], e['still'][1])[0], '-frames:v', n, '-vf', ','.join(vf) + ',fade=t=out:st=%.2f:d=0.6' % (e['seconds'] - 0.6),
       '-c:v', 'libx264', '-preset', 'veryfast', '-crf', 14, '-pix_fmt', 'yuv420p', d + '.mp4')
    ff('-f', 'lavfi', '-i', 'anullsrc=r=48000:cl=stereo', '-t', e['seconds'], d + '.wav')
    return d, n


def score(at, seconds):
    """The music under the film: [input, its volume over the time] for each stem. `score` in the plan gives each stem its points, either
    [second of the film, volume] or [part, second of its scene, volume]; `blows` are moments [part, second] the beat is to fall on."""
    def when(k, s):
        x = SPEC['film'][k]
        return at[k] + sum(second(f) < s for f in pictures(x['scene'], *x['s'])) / FPS
    plan = SPEC.get('score') or {'bed': [[0, 1.0]], 'pulse': [[0, 1.0]], 'drums': [[3, 0.0], [6, 0.9]], 'lead': [[8, 0.0], [11, 0.8]]}
    beat = 60.0 / json.load(open(AUDIO + '/music/music.json'))['sets'][SPEC['music']]['bpm']
    blows = [when(*b) for b in SPEC.get('blows', [])]
    off = min((i * 0.01 for i in range(int(beat * 100))), key=lambda o: sum(abs((t + o + beat / 2) % beat - beat / 2) for t in blows)) if blows else 0.0
    print('blows at', ['%.2f' % t for t in blows], 'the music starts %.2f s into itself' % off)
    got = []
    for stem, points in plan.items():
        pts = sorted((when(*p[:2]), p[2]) if len(p) == 3 else tuple(p) for p in points)
        e = '%.3f' % pts[-1][1]
        for (t0, v0), (t1, v1) in reversed(list(zip(pts, pts[1:]))):
            e = 'if(lt(t,%.3f),%.3f+%.4f*(t-%.3f),%s)' % (t1, v0, (v1 - v0) / max(t1 - t0, 0.001), t0, e)
        got.append([['-ss', '%.2f' % off, '-stream_loop', 9, '-i', '%s/music/%s_%s.ogg' % (AUDIO, SPEC['music'], stem)], "volume='if(lt(t,%.3f),%.3f,%s)':eval=frame" % (pts[0][0], pts[0][1], e)])
    return got


def cut(out):
    os.makedirs(OUT + '/cut', exist_ok=True)
    with ThreadPoolExecutor(4) as ex:
        jobs = [ex.submit(part, k) for k in range(len(SPEC['film']))] + [ex.submit(end)]
        parts = [j.result() for j in jobs]
    N, inp = len(parts), []
    for ext in ('.mp4', '.wav'):
        for d, _n in parts:
            inp += ['-i', d + ext]
    g = ['[%d:v]fps=%d,settb=1/%d[p%d]' % (k, FPS, FPS, k) for k in range(N)]
    v, a, t, at = '[p0]', '[%d:a]' % N, parts[0][1] / FPS, [0.0]
    for k in range(1, N):
        n = parts[k][1]
        if k < N - 1 and SPEC['film'][k].get('hard'):
            g += ['%s[p%d]concat=n=2:v=1:a=0,fps=%d,settb=1/%d[v%d]' % (v, k, FPS, FPS, k), '%s[%d:a]concat=n=2:v=0:a=1[a%d]' % (a, N + k, k)]
        else:
            x = BLEND / FPS
            g += ['%s[p%d]xfade=transition=fade:duration=%.4f:offset=%.4f[v%d]' % (v, k, x, t - x, k), '%s[%d:a]acrossfade=d=%.4f:c1=tri:c2=tri[a%d]' % (a, N + k, x, k)]
            t -= x
        at.append(t)
        t += n / FPS
        v, a = '[v%d]' % k, '[a%d]' % k
    stems = score(at, t)
    for i, (src, vol) in enumerate(stems):
        inp += src
        g.append('[%d:a]aresample=48000,%s[m%d]' % (2 * N + i, vol, i))
    g.append('%samix=inputs=%d:normalize=0,volume=%s,atrim=0:%.3f,afade=t=in:d=0.6,afade=t=out:st=%.3f:d=1.6[m]' % (''.join('[m%d]' % i for i in range(len(stems))), len(stems), SPEC.get('music_gain', 0.31), t, t - 1.6))
    g.append(a + '[m]amix=inputs=2:normalize=0,loudnorm=I=-16:TP=-1.5:LRA=11[a]')
    ff(*inp, '-filter_complex', ';'.join(g), '-map', v, '-map', '[a]', '-c:v', 'libx264', '-preset', 'medium', '-crf', 19, '-pix_fmt', 'yuv420p',
       '-c:a', 'aac', '-b:a', '160k', '-ar', 48000, '-movflags', '+faststart', '-t', '%.3f' % t, out)
    got = subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'stream=duration', '-of', 'csv=p=0', out], capture_output=True, text=True).stdout.split()
    print('%s: %.1f s, picture and sound %s' % (out, t, got))
    sys.exit(0 if len(got) == 2 and all(abs(float(x) - t) < 0.1 for x in got) else 1)


if len(sys.argv) > 1 and sys.argv[1] == 'draw':
    for scene in sys.argv[2:] or list(SPEC['scenes']):
        draw(scene)
elif len(sys.argv) > 2 and sys.argv[1] == 'cut':
    cut(os.path.abspath(sys.argv[2]))
else:
    sys.exit(__doc__)
