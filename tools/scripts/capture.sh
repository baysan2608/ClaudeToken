#!/usr/bin/env bash
# Render the real game to stills, a contact sheet and (optionally) an mp4. Linux software rendering is slow, so at most
# CAPTURE_SLOTS captures run at once across all checkouts (default 2); the rest queue.
#   tools/scripts/capture.sh <mode:seconds> <outdir> [--fps N] [--size WxH] [--every S] [--mp4] [-- extra game args]
# mode: flagship | show_earth | show_water | show_air | show_fire | soak | tour | any scenario id (idle player)
# extra game args: --cam=... --nohud --scenario=... --quality=0|1|2 --touchui --msaa=0|2|4 (see game/presentation/capture_tools.gd)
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
mkdir -p "$OUT"; rm -f "$OUT"/frame_*.jpg "$OUT"/still_*.jpg "$OUT"/sheet.jpg "$OUT"/movie.mp4
SECS="${SPEC##*:}"
LIMIT=$(( 420 + ${SECS%.*} * FPS * 2 ))     # the first run on a new kind of processor compiles every shader: minutes
[[ " ${EXTRA[*]:-} " == *" --quality="* ]] || EXTRA+=("--quality=2")
# The software renderer draws two samples per pixel exactly like one: stills show the edges of a device with four.
[[ " ${EXTRA[*]} " == *" --msaa="* || "$(uname)" == "Darwin" ]] || EXTRA+=("--msaa=4")
SLOTS="${CAPTURE_SLOTS:-2}"
while :; do
  for ((i = 0; i < SLOTS; i++)); do
    exec 9>"/tmp/fourfold_capture_$i.lock"
    if flock -n 9; then break 2; fi
  done
  sleep 1
done
OUT="$(cd "$OUT" && pwd)"
STEP=$(awk -v f="$FPS" -v e="$EVERY" 'BEGIN { n = int(f * e + 0.5); print (n < 1 ? 1 : n) }')
(( MP4 )) && NTH=1 || NTH=$STEP     # a video needs every frame, stills only every STEP-th
timeout "$LIMIT" "$ROOT/tools/scripts/godot.sh" --render --resolution "$SIZE" --fixed-fps "$FPS" --disable-vsync \
  -- "--autoplay=$SPEC" "--shots=$OUT,$NTH" --stats "${EXTRA[@]}" >"$OUT/log.txt" 2>&1 9>&- &
RUN=$!
trap 'kill -TERM "$RUN" 2>/dev/null; exit 143' TERM INT HUP     # stopped from outside: take the renderer along
wait "$RUN" || echo "capture exit $? (see $OUT/log.txt)"
trap - TERM INT HUP
exec 9>&-
if (( MP4 )); then
  ffmpeg -loglevel error -y -framerate "$FPS" -i "$OUT/frame_%03d.jpg" -vf "scale=trunc(iw/2)*2:trunc(ih/2)*2" \
    -c:v libx264 -crf 20 -pix_fmt yuv420p -movflags +faststart "$OUT/movie.mp4"
  k=0; i=0
  for f in $(ls "$OUT"/frame_*.jpg | sort -V); do    # keep every STEP-th as a still
    i=$((i + 1))
    if (( i % STEP == 0 )); then k=$((k + 1)); mv -f "$f" "$OUT/$(printf 'still_%03d.jpg' $k)"; else rm -f "$f"; fi
  done
  for f in "$OUT"/still_*.jpg; do mv -f "$f" "${f/still_/frame_}"; done
fi
N=$(ls "$OUT"/frame_*.jpg | wc -l)
ROWS=$(( (N + 2) / 3 )); (( ROWS <= 5 )) || ROWS=5   # the sheet holds at most 15 frames
ffmpeg -loglevel error -y -i "$OUT/frame_%03d.jpg" -vf "scale=640:-2,tile=3x$ROWS" -frames:v 1 -q:v 4 "$OUT/sheet.jpg"
grep -E "SCRIPT ERROR|SHADER ERROR|^ERROR: .*(shader|Shader)|\[stats\]|\[quality\]" "$OUT/log.txt" | sort | uniq -c | head -20 || true
echo "$(ls "$OUT"/frame_*.jpg | wc -l) frames, sheet: $OUT/sheet.jpg"
