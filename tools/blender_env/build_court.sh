#!/usr/bin/env bash
# Rebuild the dressed court from ArenaMap (see build_court.py). BPY_PYTHON overrides the Python that has the bpy module.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PY="${BPY_PYTHON:-/home/user/tools/bpyenv/bin/python}"
mkdir -p "$ROOT/build/scratch"
"$ROOT/tools/scripts/godot.sh" --headless -s "$ROOT/tools/blender_env/dump_arena.gd" -- "$ROOT/build/scratch/arena.json"
nice -n 5 "$PY" "$ROOT/tools/blender_env/build_inlay.py" "$ROOT/build/scratch/arena.json"
nice -n 5 "$PY" "$ROOT/tools/blender_env/build_court.py" --arena "$ROOT/build/scratch/arena.json" "$@"
