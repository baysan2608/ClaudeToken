#!/usr/bin/env python3
"""The last look before an upload: exports the iOS app and reads what came out. Slow (half a minute), so not part of test_all.sh.

    python3 tools/scripts/check_export.py                      exports with a placeholder team (works on Linux) and checks that
    python3 tools/scripts/check_export.py build/ios --shaders  checks an export that is there; baked shaders must be in it

Checks: the launch picture (never the engine's), the start colour in all its four places, every key of Info.plist the store or the
system asks for, the privacy manifest, all three icon variants, signing and the oldest iOS, and what the .pck holds: no tests, no
developer-only scripts, nothing the app cannot reach, every table it reads, the whole start list, and the baked shaders.
Exit code 1 and one line per fault. Needs nothing but Python 3.8.
"""
import json, os, plistlib, re, struct, subprocess, sys, zlib

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GAME = os.path.join(ROOT, "game")
TEAM = "ABCDE12345"
DEV_ONLY = ("tests/", "dev/monkey", "dev/run_monkey", "dev/bench", "dev/duel_stills", "dev/shot_panel", "actors/showcase_")
NEEDED = {      # Info.plist: key -> value, or None for "anything that is not empty"
    "ITSAppUsesNonExemptEncryption": False,
    "GCSupportsGameMode": True,
    "GCSupportsControllerUserInteraction": True,
    "GCSupportedGameControllers": [{"ProfileName": "ExtendedGamepad"}],
    "LSApplicationCategoryType": "public.app-category.action-games",
    "UIApplicationSupportsIndirectInputEvents": True,
    "UILaunchStoryboardName": None,
    "UISupportedInterfaceOrientations": None,
    "UIApplicationSceneManifest": None,
    "NSMicrophoneUsageDescription": None,      # the engine's library still holds the microphone code: without this text an upload is refused
}
faults, seen = [], []


def fault(text):
    faults.append(text)


def ok(text):
    seen.append(text)


def png(path):
    """Width, height, channels and the set of colours in it (up to 5000)."""
    d = open(path, "rb").read()
    assert d[:8] == b"\x89PNG\r\n\x1a\n", path
    at, idat, w, h, ch = 8, b"", 0, 0, 0
    while at < len(d):
        n, kind = struct.unpack(">I4s", d[at:at + 8])
        body = d[at + 8:at + 8 + n]
        if kind == b"IHDR":
            w, h, bits, kind_c, _, _, lace = struct.unpack(">IIBBBBB", body)
            ch = {0: 1, 2: 3, 4: 2, 6: 4}.get(kind_c, 0)
            if bits != 8 or lace or not ch:
                return w, h, ch, None
        elif kind == b"IDAT":
            idat += body
        at += 12 + n
    raw, stride, prev, cols, at = zlib.decompress(idat), w * ch, bytearray(w * ch), set(), 0
    for _ in range(h):
        f, row = raw[at], bytearray(raw[at + 1:at + 1 + stride])
        at += 1 + stride
        for i in range(stride):
            a = row[i - ch] if i >= ch else 0
            b, c = prev[i], prev[i - ch] if i >= ch else 0
            if f == 1: row[i] = (row[i] + a) & 255
            elif f == 2: row[i] = (row[i] + b) & 255
            elif f == 3: row[i] = (row[i] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                row[i] = (row[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        if len(cols) < 5000:
            cols.update(bytes(row[i:i + ch]) for i in range(0, stride, ch))
        prev = row
    return w, h, ch, cols


def pack(path):
    """{path in the pack: size}"""
    with open(path, "rb") as f:
        magic, version, _, _, _ = struct.unpack("<5I", f.read(20))
        assert magic == 0x43504447, "not a Godot pack: " + path
        flags, _ = struct.unpack("<IQ", f.read(12))
        assert not flags & 1, "the list of files is encrypted: " + path
        f.seek(struct.unpack("<Q", f.read(8))[0] if version >= 3 else f.tell() + 64)
        out = {}
        for _ in range(struct.unpack("<I", f.read(4))[0]):
            name = f.read(struct.unpack("<I", f.read(4))[0]).rstrip(b"\0").decode()
            _, size = struct.unpack("<QQ", f.read(16))
            f.read(20)
            out[name.replace("res://", "")] = size
        return out


def setting(path, key):
    m = re.search(r"^%s=(.*)$" % re.escape(key), open(path, encoding="utf-8").read(), re.M)
    return m.group(1).strip() if m else ""


def color(text):
    return tuple(round(float(v) * 255) for v in re.findall(r"[-0-9.]+", text)[:3])


def scripts():
    """{script: source without comments}, {class name: script}"""
    src, names = {}, {}
    for base, dirs, files in os.walk(GAME):
        dirs[:] = [d for d in dirs if not d.startswith(".")]
        for f in files:
            if f.endswith((".gd", ".tscn")):
                p = os.path.relpath(os.path.join(base, f), GAME).replace(os.sep, "/")
                t = open(os.path.join(base, f), encoding="utf-8").read()
                m = re.search(r"^class_name\s+(\w+)", t, re.M)
                if m:
                    names[m.group(1)] = p
                src[p] = re.sub(r"#[^\n\"]*$", "", t, flags=re.M)
    return src, names


def reached():
    """Every script that main.tscn leads to, by path or by class name."""
    src, names = scripts()
    todo, done = ["main.tscn"], set()
    while todo:
        p = todo.pop()
        if p in done or p not in src:
            continue
        done.add(p)
        for ref in re.findall(r"\"(?:res://)?([\w/.-]+\.(?:gd|tscn))\"", src[p]):
            todo += [ref, os.path.normpath(os.path.join(os.path.dirname(p), ref)).replace(os.sep, "/")]
        todo += [names[w] for w in set(re.findall(r"\b[A-Z]\w+", src[p])) if w in names]
    return {p for p in done if p.endswith(".gd")}


def check(out, shaders):
    app = os.path.join(out, "Fourfold")
    presets = os.path.join(GAME, "export_presets.cfg")
    # --- the first picture
    launch = color(setting(presets, "storyboard/custom_bg_color"))
    if color(setting(os.path.join(GAME, "project.godot"), "boot_splash/bg_color")) != launch:
        fault("project.godot, boot_splash/bg_color is not the colour of the launch screen %s" % (launch,))
    if setting(os.path.join(GAME, "project.godot"), "boot_splash/show_image") != "false":
        fault("project.godot, boot_splash/show_image must be false, or the engine's logo is the first thing people see")
    m = re.search(r"const COLOR := Color8\((\w+), (\w+), (\w+)\)", open(os.path.join(GAME, "launch/launch_loader.gd"), encoding="utf-8").read())
    if not m or tuple(int(v, 0) for v in m.groups()) != launch:
        fault("LaunchLoader.COLOR is not the colour of the launch screen %s" % (launch,))
    pics = [os.path.join(app, "Images.xcassets/SplashImage.imageset", n) for n in ("splash@2x.png", "splash@3x.png")]
    for p in pics:
        if not os.path.exists(p):
            fault("no launch picture " + p)
            continue
        cols = png(p)[3]
        if cols is None or len(cols) != 1 or tuple(next(iter(cols))[:3]) != launch:
            fault("%s is not a plain sheet of the launch colour: is it the engine's picture?" % os.path.basename(p))
    board = open(os.path.join(app, "Launch Screen.storyboard"), encoding="utf-8").read()
    m = re.search(r'key="backgroundColor" red="([\d.]+)" green="([\d.]+)" blue="([\d.]+)"', board)
    if not m or tuple(round(float(v) * 255) for v in m.groups()) != launch:
        fault("the launch screen's background is another colour")
    if 'contentMode="scaleToFill" horizontal' not in board:
        fault("the launch picture does not fill the screen (storyboard/image_scale_mode)")
    ok("launch picture: plain #%02X%02X%02X in the storyboard, its two images, the engine's start and the title" % launch)
    # --- Info.plist
    info = plistlib.load(open(os.path.join(app, "Fourfold-Info.plist"), "rb"))
    for k, want in NEEDED.items():
        if k not in info or (info[k] != want if want is not None else not info[k]):
            fault("Info.plist: %s is %r%s" % (k, info.get(k), "" if want is None else ", should be %r" % (want,)))
    ok("Info.plist: %d keys as they should be" % len(NEEDED))
    # --- privacy
    path = os.path.join(out, "PrivacyInfo.xcprivacy")
    if not os.path.exists(path):
        fault("no privacy manifest (PrivacyInfo.xcprivacy)")
    else:
        priv = plistlib.load(open(path, "rb"))
        kinds = {e["NSPrivacyAccessedAPIType"]: e["NSPrivacyAccessedAPITypeReasons"] for e in priv.get("NSPrivacyAccessedAPITypes", [])}
        for k in ("FileTimestamp", "SystemBootTime", "DiskSpace"):
            if not kinds.get("NSPrivacyAccessedAPICategory" + k):
                fault("privacy manifest: no reason given for %s, which the engine uses" % k)
        if priv.get("NSPrivacyTracking") or priv.get("NSPrivacyCollectedDataTypes") or priv.get("NSPrivacyTrackingDomains"):
            fault("privacy manifest: says that data is collected or people are tracked")
        ok("privacy manifest: no tracking, nothing collected, reasons given for %d kinds of system call" % len(kinds))
    # --- icons
    icons = os.path.join(app, "Images.xcassets/AppIcon.appiconset")
    for n, what in (("Icon-1024.png", "light"), ("Icon-1024_dark.png", "dark"), ("Icon-1024_tinted.png", "tinted")):
        p = os.path.join(icons, n)
        if not os.path.exists(p):
            fault("no %s icon (%s)" % (what, n))
            continue
        w, h, ch, _ = png(p) if what != "light" else png_head(p)
        if (w, h) != (1024, 1024):
            fault("%s icon is %d x %d" % (what, w, h))
        if what == "light" and ch in (2, 4):
            fault("the light icon has an alpha channel: the store refuses it")
    listed = json.load(open(os.path.join(icons, "Contents.json")))["images"]
    looks = {a["value"] for i in listed for a in i.get("appearances", [])}
    if looks != {"dark", "tinted"}:
        fault("the icon set lists the variants %s, should be dark and tinted" % sorted(looks))
    own = setting(presets, "icons/icon_1024x1024").strip('"').replace("res://", "")
    if not os.path.exists(os.path.join(GAME, own)):
        fault("icon file %s is gone" % own)
    ok("icons: light, dark and tinted")
    # --- signing
    proj = open(os.path.join(out, "Fourfold.xcodeproj/project.pbxproj"), encoding="utf-8").read()
    old = {float(v) for v in re.findall(r"IPHONEOS_DEPLOYMENT_TARGET = ([\d.]+)", proj)}
    if not old or min(old) < 16.0:
        fault("oldest iOS %s: never under 16.0 with this engine (docs/PERF.md)" % sorted(old))
    if set(re.findall(r'CODE_SIGN_IDENTITY = "([^"]*)"', proj)) != {"Apple Development"}:
        fault("signing identity: must be \"Apple Development\" for debug and release (automatic signing swaps it when you upload)")
    if set(re.findall(r'CODE_SIGN_STYLE = "?(\w+)', proj)) != {"Automatic"}:
        fault("signing is not automatic")
    if not re.search(r"DEVELOPMENT_TEAM = \w{10};", proj):
        fault("no team in the project")
    ok("signing: automatic, oldest iOS %s" % min(old or {0}))
    # --- the pack
    files = pack(os.path.join(out, "Fourfold.pck"))
    in_pack = {re.sub(r"(\.gdc|\.gd\.remap)$", ".gd", f) for f in files if f.endswith((".gd", ".gdc", ".gd.remap"))}
    for f in sorted(files):
        if f.startswith(DEV_ONLY):
            fault("developer file in the pack: " + f)
    live = reached()
    for f in sorted(in_pack - live):
        if not f.startswith(DEV_ONLY):
            fault("nothing in the app leads to %s: add it to exclude_filter in export_presets.cfg" % f)
    for f in sorted(live - in_pack):
        fault("the app uses %s, which is not in the pack" % f)
    ok("pack: %d files, %.1f MB, %d scripts, all of them used" % (len(files), sum(files.values()) / 1e6, len(in_pack)))
    for base, dirs, names in os.walk(GAME):
        dirs[:] = [d for d in dirs if not d.startswith(".") and d != "tests"]
        for n in names:
            p = os.path.relpath(os.path.join(base, n), GAME).replace(os.sep, "/")
            if n.endswith(".json") and p not in files:
                fault("the table %s is not in the pack: add it to include_filter" % p)
    start = json.load(open(os.path.join(GAME, "assets/launch/preload.json")))
    for f in start["files"]:
        f = f.replace("res://", "")
        if f not in files and f + ".import" not in files and f + ".remap" not in files:
            fault("on the start list but not in the pack: " + f)
    baked = [f for f in files if "shader_cache/" in f]
    ours = [f for f in files if f.startswith("assets/shader_bake/")]
    if not ours:
        fault("no materials for the shader baker in the pack (assets/shader_bake)")
    if shaders and len(baked) < 100:
        fault("only %d baked shaders: export on a Mac, with a window (tools/scripts/export_ios.sh)" % len(baked))
    ok("shaders: %d materials for the baker, %s" % (len(ours), "%d baked files" % len(baked) if baked else "nothing baked (needs a Mac)"))


def png_head(path):
    d = open(path, "rb").read(26)
    w, h, _, kind = struct.unpack(">IIBB", d[16:26])
    return w, h, {0: 1, 2: 3, 4: 2, 6: 4}.get(kind, 0), None


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    shaders = "--shaders" in sys.argv
    if args:
        out = os.path.abspath(args[0])
    else:
        out = os.path.join(ROOT, "build", "check_export")
        subprocess.run(["rm", "-rf", out], check=True)
        r = subprocess.run([os.path.join(ROOT, "tools/scripts/export_ios.sh"), TEAM, "release"], env=dict(os.environ, HEADLESS="1", OUT=out),
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, universal_newlines=True)
        for line in r.stdout.splitlines():
            if "ERROR" in line:
                fault("the exporter says: " + line.strip())
        if r.returncode != 0:
            print(r.stdout[-3000:])
            sys.exit("the export failed")
    check(out, shaders)
    for s in seen:
        print("  " + s)
    for f in faults:
        print("  FAULT  " + f)
    print("%s: %s" % (out, "%d faults" % len(faults) if faults else "ready"))
    sys.exit(1 if faults else 0)


if __name__ == "__main__":
    main()
