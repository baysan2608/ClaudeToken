#!/usr/bin/env bash
# Puts the game on the iPad or iPhone that is connected to this Mac: exports, builds, signs, installs and starts it.
#   tools/scripts/ipad.sh
# Needs Xcode with an Apple ID signed in (Xcode ▸ Settings ▸ Accounts; a free one will do, the app then opens for 7 days),
# Godot 4.7.2 with its export templates, and Developer Mode on the device (Settings ▸ Privacy & Security).
# Whatever it cannot do by itself it leaves to Xcode: it opens the project there and says what to press.
#   TEAM=ABCDE12345   another team than the one found      XCODE=/Applications/Xcode-beta.app   another Xcode
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PROJECT="$ROOT/build/ios/Fourfold.xcodeproj"
WORK="$ROOT/build/ios_build"
BUNDLE="com.fourfold.lab"
say() { printf '\n== %s\n' "$*"; }
[[ "$(uname)" == Darwin ]] || { echo "This needs a Mac: only Xcode can sign an app and put it on an iPad." >&2; exit 1; }

# Only for this script: the Mac's own choice of Xcode stays as it is.
XCODE="${XCODE:-}"
if [[ -z "$XCODE" ]]; then
  for x in /Applications/Xcode.app /Applications/Xcode-beta.app /Applications/Xcode*.app; do [[ -d "$x" ]] && XCODE="$x" && break; done
fi
[[ -d "$XCODE" ]] || { echo "No Xcode in /Applications. Install it from the App Store and open it once." >&2; exit 1; }
export DEVELOPER_DIR="$XCODE/Contents/Developer"
mkdir -p "$WORK"

by_hand() {
  say "The rest by hand, in Xcode: $1"
  echo "  1. Click Fourfold at the top of the left column, then Signing & Capabilities, and choose your Team."
  echo "     If it says the bundle identifier is not available, add a word of your own to it ($BUNDLE.yourname)."
  echo "  2. Choose your iPad at the top of the window and press Run (the triangle)."
  echo "  3. The first time the iPad may ask you to trust the developer: Settings ▸ General ▸ VPN & Device Management."
  open -a "$XCODE" "$PROJECT"
  exit 1
}

find_team() {
  security find-certificate -c "Apple Development" -p 2>/dev/null | openssl x509 -noout -subject 2>/dev/null | sed -nE 's/.*OU ?= ?([A-Z0-9]{10}).*/\1/p' | head -1
}
TEAM="${TEAM:-$(find_team)}"
[[ -n "$TEAM" ]] || TEAM="$(defaults read com.apple.dt.Xcode IDEProvisioningTeamByIdentifier 2>/dev/null | sed -nE 's/.*teamID = "?([A-Z0-9]{10})"?;.*/\1/p' | head -1)"

say "Exporting the game (a Godot window opens and closes by itself; the first time takes some minutes)"
if ! "$ROOT/tools/scripts/export_ios.sh" "${TEAM:-ABCDE12345}" release; then
  echo "Once more without preparing the shaders: the first fight may stutter, everything else is the same."
  HEADLESS=1 "$ROOT/tools/scripts/export_ios.sh" "${TEAM:-ABCDE12345}" release || { echo "The export failed. The messages above say why." >&2; exit 1; }
fi
[[ -n "$TEAM" ]] || by_hand "no signing team was found yet. Sign in under Xcode ▸ Settings ▸ Accounts."

say "Looking for the iPad"
xcrun devicectl list devices --json-output "$WORK/devices.json" >/dev/null 2>"$WORK/devices.log"
FOUND="$(python3 - "$WORK/devices.json" <<'PY' 2>/dev/null
import json, sys
best = None
for d in json.load(open(sys.argv[1])).get("result", {}).get("devices", []):
    hw, link = d.get("hardwareProperties", {}), d.get("connectionProperties", {})
    if hw.get("platform") != "iOS" or hw.get("reality", "physical") != "physical" or not hw.get("udid"):
        continue
    if link.get("pairingState") != "paired" or link.get("tunnelState") == "unavailable":
        continue
    rank = (hw.get("deviceType") == "iPad", link.get("transportType") == "wired")
    if best is None or rank > best[0]:
        best = (rank, hw["udid"], d.get("deviceProperties", {}).get("name", "the device"), hw.get("marketingName", ""))
if best:
    print("\t".join(best[1:]))
PY
)"
[[ -n "$FOUND" ]] || by_hand "no iPad was found. Connect it by cable, unlock it, tap Trust, and turn on Developer Mode."
UDID="$(printf '%s' "$FOUND" | cut -f1)"
echo "Found: $(printf '%s' "$FOUND" | cut -f2,3 | tr '\t' ',')"

build() {
  xcodebuild -project "$PROJECT" -scheme Fourfold -configuration Release -destination "id=$UDID" -derivedDataPath "$WORK" \
    -allowProvisioningUpdates -allowProvisioningDeviceRegistration DEVELOPMENT_TEAM="$TEAM" PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE" build >"$WORK/build.log" 2>&1
}
say "Building and signing (a minute or two; the whole log is in build/ios_build/build.log)"
if ! build; then
  if grep -qE "not available|cannot be registered" "$WORK/build.log"; then       # somebody else's name: take one of our own
    BUNDLE="$BUNDLE.$(printf '%s' "$TEAM" | tr '[:upper:]' '[:lower:]')"
    echo "The name is taken; trying $BUNDLE"
    build
  else
    false
  fi || { grep -E "error:" "$WORK/build.log" | sort -u | head -8; by_hand "the build did not go through (see the lines above)."; }
fi

say "Installing"
APP="$WORK/Build/Products/Release-iphoneos/Fourfold.app"
xcrun devicectl device install app --device "$UDID" "$APP" >"$WORK/install.log" 2>&1 || { tail -5 "$WORK/install.log"; by_hand "the iPad did not take the app."; }
if xcrun devicectl device process launch --device "$UDID" "$BUNDLE" >"$WORK/launch.log" 2>&1; then
  say "Done: Fourfold is running on your iPad."
else
  say "Installed. Open Fourfold on the iPad yourself."
  echo "If it says the developer is not trusted: Settings ▸ General ▸ VPN & Device Management ▸ your Apple ID ▸ Trust."
fi
