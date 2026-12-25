#!/usr/bin/env bash
# Every headless check, in parallel (about 15 s on 4 cores): sim tests in 4 shards, UI tests, script check, extra suites.
#   tools/scripts/test_all.sh [--import]     --import re-imports assets/scripts first (needed after adding files)
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
G="$ROOT/tools/scripts/godot.sh"
L="$(mktemp -d)"
trap 'rm -rf "$L"' EXIT
[[ "${1:-}" == "--import" || ! -d "$ROOT/game/.godot" ]] && timeout 300 "$G" --headless --import >"$L/import.log" 2>&1
N=4; pids=(); names=()
# Each suite gets its own user:// data (Linux), so parallel runs cannot trip over each other's saves.
run() { local n="$1"; shift; FOURFOLD_USERDATA="$L/user_$n" timeout 400 "$G" --headless "$@" >"$L/$n.log" 2>&1 & pids+=($!); names+=("$n"); }
for ((i = 0; i < N; i++)); do run "sim_$i" -s res://tests/run_tests.gd -- "--shard=$i/$N"; done
run ui -s res://tests/ui/run_ui_tests.gd
run scripts -s res://tests/check_scripts.gd
for s in "$ROOT"/game/tests/*/run_*_tests.gd; do   # extra suites: tests/<area>/run_<area>_tests.gd
  b="$(basename "$s" .gd)"; [[ -e "$s" && "$b" != run_ui_tests ]] && run "$b" -s "res://tests/$(basename "$(dirname "$s")")/$b.gd"
done
rc=0
for i in "${!pids[@]}"; do
  if wait "${pids[$i]}"; then st=ok; else st="FAILED ($?)"; rc=1; fi
  if grep -q "SCRIPT ERROR" "$L/${names[$i]}.log"; then st="$st, SCRIPT ERRORS"; rc=1; fi
  printf '%-10s %-10s %s\n' "${names[$i]}" "$st" "$(grep -E '[0-9]+ (tests|scripts)|checked|[0-9]+ passed' "$L/${names[$i]}.log" | tail -1)"
  [[ "$st" == ok ]] || grep -E -A4 "FAIL|SCRIPT ERROR" "$L/${names[$i]}.log" | head -40
done
exit $rc
