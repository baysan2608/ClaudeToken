#!/usr/bin/env bash
# Film one take of the animation lab into a contact sheet (software rendering, about 10-40 s).
#   game/tests/anim/film.sh <take> <outdir> [fps=10] [cols=6] [-- --view=34 --markers --plain --tails --dist=3 --rival]
# Takes: the _take_* functions in anim_lab.gd. Frames are written as frame_NNN.jpg plus sheet.jpg (up to 30 tiles).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../../.." && pwd)"
TAKE="$1"; OUT="$(mkdir -p "$2" && cd "$2" && pwd)"; shift 2
FPS=10; COLS=6
[[ $# -gt 0 && "$1" != "--" ]] && { FPS="$1"; shift; }
[[ $# -gt 0 && "$1" != "--" ]] && { COLS="$1"; shift; }
[[ $# -gt 0 && "$1" == "--" ]] && shift
rm -f "$OUT"/frame_*.jpg "$OUT"/sheet.jpg "$OUT"/movie.avi
timeout 240 "$ROOT/tools/scripts/godot.sh" --render --resolution "${LAB_SIZE:-800x450}" --write-movie "$OUT/movie.avi" --fixed-fps "$FPS" \
  res://tests/anim/anim_lab.tscn -- "--take=$TAKE" "$@" >"$OUT/log.txt" 2>&1 || echo "film exit $? (see $OUT/log.txt)"
grep -E "SCRIPT ERROR|SHADER ERROR|\[lab\]" -A2 "$OUT/log.txt" | sort | uniq -c | head -12 || true
ffmpeg -loglevel error -y -i "$OUT/movie.avi" -q:v 3 "$OUT/frame_%03d.jpg"
N=$(ls "$OUT"/frame_*.jpg | wc -l); ROWS=$(( (N + COLS - 1) / COLS )); (( ROWS <= 5 )) || ROWS=5
SKIP=$(( (N + COLS * ROWS - 1) / (COLS * ROWS) )); T=$(( (N + SKIP - 1) / SKIP )); ROWS=$(( (T + COLS - 1) / COLS ))
ffmpeg -loglevel error -y -i "$OUT/movie.avi" -vf "select=not(mod(n\,$SKIP)),crop=ih*${LAB_CROP:-0.8}:ih,scale=300:-2,tile=${COLS}x$ROWS" -vsync vfr -frames:v 1 -q:v 3 "$OUT/sheet.jpg"
rm -f "$OUT/movie.avi"
echo "$N frames (every $SKIP on the sheet): $OUT/sheet.jpg"
