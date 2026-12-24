#!/usr/bin/env bash
# Render the real game to stills, a contact sheet and (optionally) an mp4. Linux software rendering is slow, so at most
# CAPTURE_SLOTS captures run at once across all checkouts (default 2); the rest queue.
#   tools/scripts/capture.sh <mode:seconds> <outdir> [--fps N] [--size WxH] [--every S] [--mp4] [-- extra game args]
# mode: flagship | show_earth | show_water | show_air | show_fire | soak | tour | any scenario id (idle player)
# extra game args: --cam=... --nohud --scenario=... --quality=0|1|2 --touchui (see game/presentation/capture_tools.gd)
# Example (12 s wall): tools/scripts/capture.sh flagship:4 /tmp/out --every 0.5 -- --cam=orbit:player,2.2,1.4,20 --nohud
# --fps must be >= 10 (below 7.5 the engine cannot fit 60 Hz physics into a frame and the capture never ends).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SPEC="$1"; OUT="$2"; shift 2
FPS=10; SIZE=1280x592; EVERY=0.5; MP4=0; EXTRA=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --fps) FPS="$2"; shift 2;;
    --size) SIZE="$2"; shift 2;;
    --every) EVERY="$2"; shift 2;;
    --mp4) MP4=1; shift;;
    --) shift; EXTRA=("$@"); break;;
    *) echo "unknown option $1" >&2; exit 2;;
  esac
done
(( FPS >= 10 )) || { echo "--fps must be >= 10" >&2; exit 2; }
mkdir -p "$OUT"; rm -f "$OUT"/frame_*.jpg "$OUT"/sheet.jpg "$OUT"/movie.avi
SECS="${SPEC##*:}"
LIMIT=$(( 90 + ${SECS%.*} * FPS * 2 ))
[[ " ${EXTRA[*]:-} " == *" --quality="* ]] || EXTRA+=("--quality=2")
SLOTS="${CAPTURE_SLOTS:-2}"
while :; do
  for ((i = 0; i < SLOTS; i++)); do
    exec 9>"/tmp/fourfold_capture_$i.lock"
    if flock -n 9; then break 2; fi
  done
  sleep 1
done
timeout "$LIMIT" "$ROOT/tools/scripts/godot.sh" --render --resolution "$SIZE" --write-movie "$OUT/movie.avi" --fixed-fps "$FPS" \
  -- "--autoplay=$SPEC" --stats "${EXTRA[@]}" >"$OUT/log.txt" 2>&1 9>&- || echo "capture exit $? (see $OUT/log.txt)"
exec 9>&-
ffmpeg -loglevel error -y -i "$OUT/movie.avi" -vf "fps=1/$EVERY" -q:v 3 "$OUT/frame_%03d.jpg"
N=$(ls "$OUT"/frame_*.jpg | wc -l)
ROWS=$(( (N + 2) / 3 )); (( ROWS <= 5 )) || ROWS=5   # the sheet holds at most 15 frames
ffmpeg -loglevel error -y -i "$OUT/movie.avi" -vf "fps=1/$EVERY,scale=640:-2,tile=3x$ROWS" -frames:v 1 -q:v 4 "$OUT/sheet.jpg"
if [[ $MP4 == 1 ]]; then
  ffmpeg -loglevel error -y -i "$OUT/movie.avi" -an -c:v libx264 -crf 20 -pix_fmt yuv420p -movflags +faststart "$OUT/movie.mp4"
fi
rm -f "$OUT/movie.avi"
grep -E "SCRIPT ERROR|SHADER ERROR|^ERROR: .*(shader|Shader)|\[stats\]|\[quality\]" "$OUT/log.txt" | sort | uniq -c | head -20 || true
echo "$(ls "$OUT"/frame_*.jpg | wc -l) frames, sheet: $OUT/sheet.jpg"
