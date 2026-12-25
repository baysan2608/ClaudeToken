#!/usr/bin/env bash
# Exports the Godot project as an Xcode project for iOS (export_project_only).
#   tools/scripts/export_ios.sh <APPLE_TEAM_ID> [debug|release]
# Output: build/ios/Fourfold.xcodeproj (+ Fourfold.pck). Open it in Xcode, pick your device and Run (docs/APP_STORE.md).
# The Team ID is the 10-character ID from developer.apple.com > Membership.
# It is written only into a temporary copy of export_presets.cfg, never committed.
#
# The shaders are compiled on the Mac while exporting ("shader baker"), or the first fight on a new phone stutters. That needs a
# window: over ssh, or with HEADLESS=1, nothing is baked. A release export that comes out without baked shaders stops with an error;
# HEADLESS=1 says that you know. OUT=<directory> exports to somewhere else than build/ios.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TEAM="${1:?usage: export_ios.sh <APPLE_TEAM_ID> [debug|release]}"
MODE="${2:-debug}"
OUT="${OUT:-$ROOT/build/ios}"
PRESETS="$ROOT/game/export_presets.cfg"
[[ "$MODE" == debug || "$MODE" == release ]] || { echo "The second word is debug or release, not \"$MODE\"." >&2; exit 1; }
[[ "$TEAM" =~ ^[A-Z0-9]{10}$ ]] || { echo "\"$TEAM\" is not a Team ID: ten capital letters and digits (developer.apple.com > Membership)." >&2; exit 1; }
[[ -e "$PRESETS.bak" ]] && { echo "$PRESETS.bak is left over from an export that was cut short. Compare it with export_presets.cfg, delete it, try again." >&2; exit 1; }
cp "$PRESETS" "$PRESETS.bak"
trap 'mv "$PRESETS.bak" "$PRESETS"' EXIT
sed -i.tmp "s/^application\/app_store_team_id=.*/application\/app_store_team_id=\"$TEAM\"/" "$PRESETS" && rm -f "$PRESETS.tmp"
mkdir -p "$OUT"
rm -f "$OUT/Fourfold.pck"      # or a failed export leaves the last one lying there

run() { "$ROOT/tools/scripts/godot.sh" "$@" "--export-$MODE" "iOS" "$OUT/Fourfold.ipa"; }
if [[ "$(uname)" == "Darwin" && -z "${HEADLESS:-}" ]]; then
  if ! run --rendering-method mobile; then
    if [[ "$MODE" == release ]]; then
      echo "ERROR: the export with a window failed, so no shaders were baked. Run this on the Mac's own screen (not over ssh)." >&2
      exit 1
    fi
    echo "WARNING: the export with a window failed. Trying without one: no baked shaders, the first fight will stutter." >&2
    run --headless
  fi
else
  run --headless
fi

PCK="$OUT/Fourfold.pck"
[[ -s "$PCK" ]] || { echo "ERROR: the export wrote no $PCK. The messages above say why." >&2; exit 1; }
if LC_ALL=C grep -aq 'shader_cache/' "$PCK"; then
  echo "Baked shaders: yes."
elif [[ "$MODE" == release && -z "${HEADLESS:-}" ]]; then
  echo "ERROR: no baked shaders in $PCK. Do not upload this build: every new phone would stutter through its first fight." >&2
  echo "       Bake on a Mac with a window. If you want the export as it is, set HEADLESS=1." >&2
  exit 1
else
  echo "Baked shaders: NO. Good enough for trying things out, not for the store."
fi
echo "Xcode project: $OUT/Fourfold.xcodeproj"
