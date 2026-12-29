#!/usr/bin/env bash
# Run the Godot editor binary against the game project.
#   tools/scripts/godot.sh                 open/play the game (desktop window)
#   tools/scripts/godot.sh --headless ...  logic only, no rendering (tests, soak)
#   tools/scripts/godot.sh --render ...    rendered run for captures (on Linux: Vulkan lavapipe under Xvfb;
#                                          on macOS: a normal window using Metal)
# GODOT_BIN overrides the binary. Defaults: macOS /Applications/Godot.app (or ~/Applications),
# Linux cloud container /home/user/tools/godot, else `godot` on PATH.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
if [[ -z "${GODOT_BIN:-}" ]]; then
  for c in /Applications/Godot.app/Contents/MacOS/Godot "$HOME/Applications/Godot.app/Contents/MacOS/Godot" \
           /home/user/tools/godot "$(command -v godot 2>/dev/null || true)"; do
    if [[ -n "$c" && -x "$c" ]]; then GODOT_BIN="$c"; break; fi
  done
fi
if [[ -z "${GODOT_BIN:-}" ]]; then
  echo "Godot 4.7.2 not found. Install it (godotengine.org) or set GODOT_BIN=/path/to/Godot" >&2
  exit 1
fi
# Parallel cloud checkouts (git worktrees): keep each one's user:// data (saves, settings) apart.
if [[ -z "${FOURFOLD_USERDATA:-}" && "$(uname)" == "Linux" && -f "$ROOT/.git" && " $* " != *" --export"* ]]; then
  FOURFOLD_USERDATA="$ROOT/build/userdata"
fi
if [[ -n "${FOURFOLD_USERDATA:-}" ]]; then
  mkdir -p "$FOURFOLD_USERDATA"
  export XDG_DATA_HOME="$FOURFOLD_USERDATA"
fi
if [[ "${1:-}" == "--render" ]]; then
  shift
  if [[ "$(uname)" == "Darwin" ]]; then
    exec "$GODOT_BIN" --path "$ROOT/game" "$@"
  fi
  export VK_ICD_FILENAMES="${VK_ICD_FILENAMES:-/usr/share/vulkan/icd.d/lvp_icd.json}"
  # Its optimiser loses the sun on surfaces that small lights touch (docs/ENVIRONMENT.md): off, unless the caller says otherwise.
  export GALLIVM_PERF="${GALLIVM_PERF:-nopt}"
  # The software renderer caches machine code; a cloud container can wake up on another CPU, where that code crashes.
  CPU="$(sed -n 's/^flags[^:]*: //p;s/^model name[^:]*: //p' /proc/cpuinfo | head -2 | md5sum | cut -c1-8)"
  export MESA_SHADER_CACHE_DIR="${MESA_SHADER_CACHE_DIR:-$HOME/.cache/mesa_$CPU}"
  mkdir -p "$MESA_SHADER_CACHE_DIR"
  # A caller's render lock ('flock <file> godot.sh --render ...') must not pass to the display server: one left
  # behind by a killed run would hold the lock for good.
  exec 3>&- 4>&- 5>&- 6>&- 7>&- 8>&- 9>&-
  exec xvfb-run -a -s "-screen 0 2800x2100x24" "$GODOT_BIN" --path "$ROOT/game" --audio-driver Dummy "$@"
fi
exec "$GODOT_BIN" --path "$ROOT/game" "$@"
