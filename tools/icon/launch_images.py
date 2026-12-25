#!/usr/bin/env python3
"""Writes the launch pictures of the iOS app: plain sheets in one colour, so that the system's launch screen, the engine's start
and the first frame of the title are the same picture on every device (docs/APP_STORE.md, "The start").

    python3 tools/icon/launch_images.py

The colour is written in four places that must agree (tests/ship checks it): here, LaunchLoader.COLOR (game/launch/launch_loader.gd),
application/boot_splash/bg_color (game/project.godot) and storyboard/custom_bg_color (game/export_presets.cfg).
"""
import os, struct, zlib

COLOR = (0x17, 0x19, 0x1F)
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "game", "assets", "launch")


def png(path, side):
    row = b"\0" + bytes(COLOR) * side
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", side, side, 8, 2, 0, 0, 0))
                + chunk(b"sRGB", b"\0") + chunk(b"IDAT", zlib.compress(row * side, 9)) + chunk(b"IEND", b""))


os.makedirs(OUT, exist_ok=True)
png(os.path.join(OUT, "launch_2x.png"), 128)      # stretched over the whole screen
png(os.path.join(OUT, "launch_3x.png"), 192)
