#!/usr/bin/env bash
# Rebuild a dressed court from ArenaMap: build_court.sh [lab|cistern|kiln] [--quick|--mesh-only|--maps-only] (see build_court.py).
# BPY_PYTHON overrides the Python that has the bpy module.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PY="${BPY_PYTHON:-/home/user/tools/bpyenv/bin/python}"
ARENA=lab
if [[ "${1:-}" != "" && "${1:-}" != --* ]]; then ARENA="$1"; shift; fi
J="$ROOT/build/scratch/arena_$ARENA.json"
mkdir -p "$ROOT/build/scratch"
"$ROOT/tools/scripts/godot.sh" --headless -s "$ROOT/tools/blender_env/dump_arena.gd" -- "$J" "$ARENA"
nice -n 10 "$PY" "$ROOT/tools/blender_env/build_inlay.py" "$J"
nice -n 10 "$PY" "$ROOT/tools/blender_env/build_court.py" --arena "$J" "$@"
