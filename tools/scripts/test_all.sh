#!/usr/bin/env bash
# Every headless check, one job per core, the longest jobs first: 221 s of CPU. Measured on 4 cores that other programs
# were using too: 136 s; 68 s when the tests were given priority over them. Never measured on a quiet machine.
#   tools/scripts/test_all.sh [--import]     --import re-imports assets/scripts first (needed after adding files)
#   JOBS=8 tools/scripts/test_all.sh         another number of jobs at a time
# The simulation and interface suites are dealt into shares; game/tests/<area>/run_<area>_tests.gd run by themselves.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
G="$ROOT/tools/scripts/godot.sh"
SIM=3; UI=3

# One job (called by xargs below): test_all.sh --job <log directory> <name>. Each gets its own user:// data, so parallel
# runs cannot trip over each other's saves. The exit code and the seconds go to <name>.rc.
if [[ "${1:-}" == --job ]]; then
  L="$2"; n="$3"; b="$SECONDS"
  case "$n" in
    sim_*) a=(-s res://tests/run_tests.gd -- "--shard=${n#sim_}/$SIM") ;;
    ui_*) a=(--fixed-fps 60 -s res://tests/ui/run_ui_tests.gd -- "--shard=${n#ui_}/$UI") ;;
    match_*) a=(-s res://tests/sim/run_match_tests.gd -- "--shard=${n#match_}/2") ;;
    run_pipeline_tests) a=(--fixed-fps 60 -s res://tests/vfx/run_pipeline_tests.gd) ;;
    scripts) a=(-s res://tests/check_scripts.gd) ;;
    test_scripts) a=(-s res://tests/check_scripts.gd -- --tests) ;;
    *) a=(-s "$(cd "$ROOT/game" && ls tests/*/"$n.gd" | sed 's#^#res://#')") ;;
  esac
  TIMEFORMAT='%U %S'
  { time FOURFOLD_USERDATA="$L/user_$n" timeout --foreground 900 "$G" --headless "${a[@]}" >"$L/$n.log" 2>&1; } 2>"$L/$n.cpu"
  echo "$? $((SECONDS - b)) $(awk '{ printf "%.0f", $1 + $2 }' "$L/$n.cpu")" >"$L/$n.rc"
  exit 0
fi

L="$(mktemp -d)"
trap 'rm -rf "$L"' EXIT
[[ "${1:-}" == "--import" || ! -d "$ROOT/game/.godot" ]] && timeout 300 "$G" --headless --import >"$L/import.log" 2>&1
names=(run_pipeline_tests run_game_tests match_0 match_1)
for ((i = 0; i < SIM; i++)); do names+=("sim_$i"); done
for ((i = 0; i < UI; i++)); do names+=("ui_$i"); done
for s in "$ROOT"/game/tests/*/run_*_tests.gd; do
  b="$(basename "$s" .gd)"
  case "$b" in run_ui_tests | run_pipeline_tests | run_game_tests | run_match_tests) ;; *) names+=("$b") ;; esac
done
names+=(scripts test_scripts)
JOBS="${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)}"
printf '%s\n' "${names[@]}" | xargs -P "$JOBS" -n 1 "${BASH_SOURCE[0]}" --job "$L"

rc=0; all=0
printf '%-18s %5s %5s\n' "" time CPU
for n in "${names[@]}"; do
  code=255; secs=0; cpu=0
  [[ -s "$L/$n.rc" ]] && read -r code secs cpu <"$L/$n.rc"
  all=$((all + cpu))
  if [[ "$code" == 0 ]]; then st=ok; else st="FAILED ($code)"; rc=1; fi
  if grep -q "SCRIPT ERROR" "$L/$n.log"; then st="$st, SCRIPT ERRORS"; rc=1; fi
  if grep -q "still in use at exit\|were leaked" "$L/$n.log"; then st="$st, LEAKS AT EXIT"; rc=1; fi
  printf '%-18s %4s s %4s s  %-8s %s\n' "$n" "$secs" "$cpu" "$st" "$(grep -E '[0-9]+ (tests|scripts)|checked|[0-9]+ passed' "$L/$n.log" | tail -1)"
  [[ "$st" == ok ]] || grep -E -A4 "FAIL|SCRIPT ERROR|at exit|leaked" "$L/$n.log" | head -40
done
[[ -n "${KEEP_LOGS:-}" ]] && mkdir -p "$KEEP_LOGS" && cp "$L"/*.log "$KEEP_LOGS"/
echo "$([[ $rc == 0 ]] && echo "all green" || echo "NOT GREEN") in $SECONDS s, $all s of CPU"
exit $rc
