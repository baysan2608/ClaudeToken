#!/usr/bin/env bash
# Puts the game on the iPad or iPhone that is connected to this Mac. One line in the Terminal, the first time and for every update:
#   bash -c "$(curl -fsSL https://raw.githubusercontent.com/baysan2608/ClaudeToken/claude/kind-noether-t8enqd/tools/scripts/ipad.sh)"
# That keeps the project in ~/Fourfold. In a copy you work in yourself: tools/scripts/ipad.sh (takes it as it is, fetches no update).
#
# What only you can do comes first, and it says what: Xcode with your Apple ID (a free one will do, the app then opens for 7 days), the
# iPad on its cable with Developer Mode on. Then it works alone: it fetches the game (200 MB), Godot and its iOS template if they are missing (370 MB),
# exports, builds, signs, installs and starts. What it cannot do it leaves to Xcode, and says what to press.
# None of the Mac's settings are changed, its choice of Xcode included.
#   TEAM=ABCDE12345   another team     XCODE=/path/to/Xcode.app   another Xcode     DIR=<folder>   instead of ~/Fourfold
# Macs have an old bash (3.2). Tested on Linux with that bash and stand-ins for Apple's tools, not yet on a Mac.
set -uo pipefail
REPO="https://github.com/baysan2608/ClaudeToken.git"
BRANCH="claude/kind-noether-t8enqd"
VER="4.7.2"
GET="https://github.com/godotengine/godot/releases/download/$VER-stable"
GODOT_SUM="38aa16e5bba2083941fc5b3e54be0089bd4cc35e32415f5b9fd9a8a6a7b9818255d44532ea8ef94b5aef56c4b407c2d634fa4f657e4ebe681ebbf59b7bac69ca"
TEMPLATE_SUM="3c51009a12173c1050050f169ea6e9b58737500ed38bfa947b36af015cf96e35adc9b140378f01702e8268fca5bf0d25f98b26d36c3a0f12872878c01eb8a661"

say() { printf '\n== %s\n' "$*"; }
stop() { echo "$*" >&2; exit 1; }
# "Press Return": 0 done, 1 the answer was q, 2 nobody is there to answer (no terminal).
again() {
  [[ -t 0 ]] || return 2
  local a
  read -r -p "  Press Return when that is done (q to stop): " a
  [[ "$a" != [Qq]* ]]
}
ask() { # yes is the answer of Return; without a terminal it is no
  [[ -t 0 ]] || return 1
  local a
  read -r -p "  $1 [Y/n] " a
  [[ -z "$a" || "$a" == [Yy]* ]]
}
fetch() { # address, sha512, file
  curl -fL --retry 4 --retry-delay 3 --progress-bar -o "$3" "$1" && echo "$2  $3" | shasum -a 512 -c - >/dev/null 2>&1
}

[[ "$(uname)" == Darwin ]] || stop "This needs a Mac: only Xcode can sign an app and put it on an iPad."
ROOT=""
SELF="${BASH_SOURCE[0]:-}"
if [[ -n "$SELF" && -f "$SELF" ]]; then ROOT="$(cd "$(dirname "$SELF")/../.." && pwd)"; fi
[[ -f "$ROOT/game/project.godot" ]] || ROOT=""

# ---------------------------------------------------------------- Xcode: the newest this Mac can run, wherever it lies
xcode_version() { defaults read "$1/Contents/Info" CFBundleShortVersionString 2>/dev/null; }
find_xcode() {
  local x v best=0 pick="" any=""
  while IFS= read -r x; do
    [[ -x "$x/Contents/Developer/usr/bin/xcodebuild" ]] || continue
    any="${any:-$x}"
    DEVELOPER_DIR="$x/Contents/Developer" xcodebuild -version >/dev/null 2>&1 || continue
    v="$(xcode_version "$x" | awk -F. '{print $1 * 100 + $2}')"
    if (( ${v:-0} > best )); then best="$v"; pick="$x"; fi
  done < <(ls -d /Applications/Xcode*.app "$HOME"/Applications/Xcode*.app "$HOME"/Downloads/Xcode*.app "$HOME"/Desktop/Xcode*.app 2>/dev/null
    mdfind "kMDItemCFBundleIdentifier == 'com.apple.dt.Xcode'" 2>/dev/null)
  printf '%s' "${pick:-$any}"
}
XCODE="${XCODE:-$(find_xcode)}"
[[ -d "$XCODE" ]] || stop "No Xcode was found on this Mac. Install it from the App Store, open it once, then start this again."
export XCODE DEVELOPER_DIR="$XCODE/Contents/Developer"       # only for this script and what it starts
agree() { # until its licence is accepted, nothing of Xcode works, git included
  if ! { xcodebuild -license check && xcodebuild -checkFirstLaunchStatus; } >/dev/null 2>&1; then
    say "Xcode $(xcode_version "$XCODE") opens now"
    echo "  Agree to its licence and let it install what it asks for."
    open -a "$XCODE"
    again; [[ $? == 1 ]] && exit 1
  fi
  return 0
}

# ---------------------------------------------------------------- the project, when this was started by the line from the web
get_project() { # always just the newest state, 200 MB at the most: all that lies between an old copy and it would be more than 1 GB
  ROOT="$1"
  if [[ ! -e "$ROOT" ]]; then
    say "Fetching the game into $ROOT (about 200 MB)"
    git clone --depth 1 --single-branch -b "$BRANCH" "$REPO" "$ROOT"
    return
  fi
  local had
  [[ "$(git -C "$ROOT" symbolic-ref --short HEAD 2>/dev/null)" == "$BRANCH" ]] || return 1
  had="$(git -C "$ROOT" rev-parse -q --verify "refs/remotes/origin/$BRANCH")"
  [[ -n "$had" && "$(git -C "$ROOT" rev-parse HEAD)" == "$had" ]] || return 1                          # commits of the owner's own
  [[ -z "$(git -C "$ROOT" status --porcelain | grep -vE '(\.import|\.uid|\.DS_Store)"?$')" ]] || return 1       # or changes: those three come by themselves
  say "Fetching what is new into $ROOT"
  git -C "$ROOT" fetch --depth 1 origin "+refs/heads/$BRANCH:refs/remotes/origin/$BRANCH" && git -C "$ROOT" reset -q --hard "refs/remotes/origin/$BRANCH"
}
if [[ -z "$ROOT" ]]; then
  agree
  DIR="${DIR:-$HOME/Fourfold}"
  if ! get_project "$DIR"; then       # never touch work of the owner's own: take a second folder
    echo "$DIR stays as it is: there is work of its own in it, or it could not be brought up to date. Using $DIR-latest instead."
    if ! get_project "$DIR-latest"; then
      [[ -f "$ROOT/tools/scripts/ipad.sh" ]] || stop "The game could not be fetched. The messages above say why."
      echo "$ROOT is not brought up to date for the same reason. Going on with what is in it."
    fi
  fi
  exec bash "$ROOT/tools/scripts/ipad.sh"
fi

PROJECT="$ROOT/build/ios/Fourfold.xcodeproj"
WORK="$ROOT/build/ios_build"
MAC="$ROOT/build/mac"
BUNDLE="com.fourfold.lab"
mkdir -p "$WORK" "$MAC"
if command -v caffeinate >/dev/null; then caffeinate -i -w $$ & fi       # the Mac does not fall asleep meanwhile

by_hand() {
  say "The rest by hand, in Xcode: $1"
  echo "  1. Click Fourfold at the top of the left column, then Signing & Capabilities, and choose your Team."
  echo "     If it says the bundle identifier is not available, add a word of your own to it ($BUNDLE.yourname)."
  echo "  2. Choose your iPad at the top of the window and press Run (the triangle)."
  echo "  3. The first time the iPad may ask you to trust the developer: Settings ▸ General ▸ VPN & Device Management."
  open -a "$XCODE" "$PROJECT"
  exit 1
}

# ================================================================ what only you can do
say "Xcode $(xcode_version "$XCODE"): $XCODE"
agree

# The team of the signing certificate if Xcode still knows it, else one of Xcode's accounts, a paid one before a free one.
find_team() {
  local known cert
  known="$(defaults read com.apple.dt.Xcode 2>/dev/null | awk '/isFreeProvisioningTeam/ {f = $3 + 0} /teamID =/ {gsub(/[";]/, "", $3); print f, $3}' |
    sort -u | cut -d " " -f 2)"
  cert="$(security find-certificate -c "Apple Development" -p 2>/dev/null | openssl x509 -noout -subject 2>/dev/null |
    sed -nE 's/.*OU ?= ?([A-Z0-9]{10}).*/\1/p' | head -1)"
  if [[ -n "$cert" ]] && { [[ -z "$known" ]] || grep -qx "$cert" <<<"$known"; }; then echo "$cert"; else head -1 <<<"$known"; fi
}
TEAM="${TEAM:-$(find_team)}"
for _ in 1 2; do
  [[ -z "$TEAM" ]] || break
  say "Your Apple ID"
  echo "  Xcode opens now. In the menu: Xcode ▸ Settings ▸ Accounts ▸ + ▸ Apple ID, and sign in. A free one will do."
  open -a "$XCODE"
  again; [[ $? == 1 ]] && exit 1
  TEAM="$(find_team)"
done

# The device that is meant: one on the cable before others, an iPad before an iPhone. JavaScript, because every Mac can run that.
PICK='function run(args) {
  var best = null;
  JSON.parse(args[0]).result.devices.forEach(function (d) {
    var h = d.hardwareProperties || {}, c = d.connectionProperties || {}, p = d.deviceProperties || {}, os = String(p.osVersionNumber || "");
    if (!h.udid || !/^(iPad|iPhone)$/.test(h.deviceType || "")) return;
    if ((h.reality || "physical") !== "physical" || c.transportType === "sameMachine" || d.visibilityClass === "Simulator") return;
    var near = c.tunnelState !== "unavailable", state = "ready";
    if (!near) state = "far";
    else if (c.pairingState !== "paired") state = "trust";
    else if (parseInt(os, 10) < 17) state = "old";
    else if (p.developerModeStatus === "disabled") state = "mode";
    var score = (near && c.transportType === "wired" ? 4 : 0) + (h.deviceType === "iPad" ? 2 : 0) + (state === "ready" ? 1 : 0);
    if (!best || score > best.score) best = {score: score, line: [state, h.udid, h.marketingName || h.deviceType, os, p.name || ""].join("|")};
  });
  return best ? best.line : "none||||";
}'
look() {
  rm -f "$WORK/devices.json"
  xcrun devicectl list devices --json-output "$WORK/devices.json" >/dev/null 2>"$WORK/devices.log"
  IFS='|' read -r STATE UDID MODEL SYSTEM NAME <<<"$(osascript -l JavaScript -e "$PICK" "$(cat "$WORK/devices.json" 2>/dev/null)" 2>/dev/null)"
}
want_device() { # returns once a device is ready; without a terminal it looks only once
  while look; do
    case "$STATE" in
      ready) echo "  $NAME: $MODEL, system $SYSTEM"; return 0 ;;
      old) stop "  $NAME has system $SYSTEM. The game needs 17 or later: Settings ▸ General ▸ Software Update." ;;
      mode)
        echo "  On $NAME: Settings ▸ Privacy & Security ▸ Developer Mode (at the very bottom), switch it on."
        echo "  It restarts. Unlock it and tap Turn On." ;;
      trust) echo "  On $NAME: unlock it, tap Trust, enter its code." ;;
      *) echo "  Connect the iPad to this Mac with a cable and unlock it. If it asks whether to trust this computer: Trust." ;;
    esac
    again || return
  done
}
say "Your iPad"
want_device; [[ $? == 1 ]] && exit 1

# Godot prepares the shaders with it. This is the same question that Godot asks it.
metal_ok() { echo | xcrun -sdk iphoneos metal -E -dM -x metal -mtargetos=ios17.0 - 2>/dev/null | grep -q __METAL_VERSION__; }
if ! metal_ok; then
  say "Apple's Metal Toolchain is missing in Xcode"
  echo "  With it this Mac prepares the effects once. Without it the iPad does so while you play, and stutters at first."
  if ask "Fetch it from Apple (about 700 MB)?"; then
    xcodebuild -downloadComponent MetalToolchain
    metal_ok || echo "  That did not work. Going on without it."
  else
    echo "  Going on without it. Later: xcodebuild -downloadComponent MetalToolchain"
  fi
fi

# ================================================================ what goes by itself
say "From here on it works alone. Keep the iPad connected."
echo "  Only if the Mac asks whether codesign may use a key: enter the Mac's password and choose Always Allow."
FREE="$(df -k "$ROOT" | awk 'NR == 2 {print int($4 / 1048576)}')"
(( ${FREE:-99} >= 8 )) || echo "  Only $FREE GB are free on this Mac. It may need up to 8."

is_godot() { [[ -x "$1" && "$("$1" --version 2>/dev/null | tail -1)" == "$VER.stable.official"* ]]; }
get_godot() {
  local g
  for g in "${GODOT_BIN:-}" /Applications/Godot.app/Contents/MacOS/Godot "$HOME/Applications/Godot.app/Contents/MacOS/Godot" \
    "$MAC/Godot.app/Contents/MacOS/Godot"; do
    if is_godot "$g"; then export GODOT_BIN="$g"; return 0; fi
  done
  say "Fetching Godot $VER (170 MB)"
  fetch "$GET/Godot_v$VER-stable_macos.universal.zip" "$GODOT_SUM" "$MAC/godot.zip" && unzip -qo "$MAC/godot.zip" -d "$MAC" && rm -f "$MAC/godot.zip"
  export GODOT_BIN="$MAC/Godot.app/Contents/MacOS/Godot"
  is_godot "$GODOT_BIN"
}
get_godot || stop "Godot could not be fetched. Get $VER from godotengine.org, put it into Applications, start this again."

# Godot's templates for all systems are one file of 1.3 GB. The one for iOS is a stretch of 200 MB in it: with the head and the tail of a
# .gz file around that stretch, gunzip unpacks it.
get_template() {
  local dir="$HOME/Library/Application Support/Godot/export_templates/$VER.stable" size
  size="$(wc -c 2>/dev/null <"$dir/ios.zip")"
  (( ${size:-0} == 202976946 )) && return 0
  say "Fetching Godot's template for iOS (200 MB)"
  mkdir -p "$dir"
  curl -fL --retry 4 --retry-delay 3 --progress-bar -r 447028165-645471036 -o "$MAC/template.part" "$GET/Godot_v$VER-stable_export_templates.tpz" || return 1
  { printf '\037\213\010\000\000\000\000\000\000\003'; cat "$MAC/template.part"; printf '\065\363\227\064\262\056\031\014'; } | gunzip >"$MAC/ios.zip"
  echo "$TEMPLATE_SUM  $MAC/ios.zip" | shasum -a 512 -c - >/dev/null 2>&1 || return 1
  mv "$MAC/ios.zip" "$dir/ios.zip" && printf '%s\n' "$VER.stable" >"$dir/version.txt" && rm -f "$MAC/template.part"
}
get_template || stop "The template could not be fetched. In Godot: Editor ▸ Manage Export Templates ▸ Download, then start this again."

say "Preparing pictures, models and sounds (minutes the first time, seconds later)"
"$ROOT/tools/scripts/godot.sh" --headless --import >"$WORK/import.log" 2>&1 || { tail -5 "$WORK/import.log"; echo "  (going on; the whole log is build/ios_build/import.log)"; }

say "Exporting the game (a Godot window opens and closes by itself; preparing the shaders takes a while the first time)"
if ! "$ROOT/tools/scripts/export_ios.sh" "${TEAM:-ABCDE12345}" release; then
  echo "Once more without preparing the shaders: the first fight may stutter, everything else is the same."
  HEADLESS=1 "$ROOT/tools/scripts/export_ios.sh" "${TEAM:-ABCDE12345}" release || stop "The export failed. The messages above say why."
fi
[[ -n "$TEAM" ]] || by_hand "no signing team was found. Sign in under Xcode ▸ Settings ▸ Accounts."
[[ "$STATE" == ready ]] || by_hand "no iPad was ready. Connect it by cable, unlock it, tap Trust, and turn on Developer Mode."

LOG="$WORK/build.log"
build() {
  xcodebuild -project "$PROJECT" -scheme Fourfold -configuration Release -destination "id=$UDID" -destination-timeout 180 -derivedDataPath "$WORK" \
    -allowProvisioningUpdates -allowProvisioningDeviceRegistration DEVELOPMENT_TEAM="$TEAM" PRODUCT_BUNDLE_IDENTIFIER="$BUNDLE" build >"$LOG" 2>&1
}
say "Building and signing (some minutes; the whole log is in build/ios_build/build.log)"
DID=""
until build; do
  if [[ "$DID" != *name* ]] && grep -q "cannot be registered to your development team" "$LOG"; then       # somebody else's name: take one of our own
    DID="$DID name"
    BUNDLE="$BUNDLE.$(printf '%s' "$TEAM" | tr '[:upper:]' '[:lower:]')"
    echo "  The app's name is taken at Apple; trying $BUNDLE"
  elif [[ "$DID" != *platform* ]] && grep -qE "iOS [0-9.]+ is not installed" "$LOG"; then
    DID="$DID platform"
    echo "  This Xcode does not have its part for iOS yet."
    ask "Fetch it from Apple (8 GB or more)?" || by_hand "fetch it under Xcode ▸ Settings ▸ Components ▸ iOS."
    xcodebuild -downloadPlatform iOS
  elif [[ "$DID" != *device* ]] && grep -qiE "is locked|unlock |developer mode|is not connected|unable to find a (destination|device)" "$LOG"; then
    DID="$DID device"
    echo "  Xcode does not reach the iPad. Unlock it and leave it on."
    want_device || by_hand "the iPad was not ready."
  else
    grep -E "error:" "$LOG" | sort -u | head -8
    by_hand "the build did not go through (see the lines above)."
  fi
done

say "Installing"
APP="$WORK/Build/Products/Release-iphoneos/Fourfold.app"
until xcrun devicectl device install app --device "$UDID" "$APP" >"$WORK/install.log" 2>&1; do
  tail -5 "$WORK/install.log"
  echo "  The iPad did not take the app. Unlock it and leave it connected."
  again || by_hand "the iPad did not take the app."
done
until xcrun devicectl device process launch --device "$UDID" "$BUNDLE" >"$WORK/launch.log" 2>&1; do
  say "Installed, but the iPad does not start it yet"
  echo "  If the iPad says the developer is not trusted: Settings ▸ General ▸ VPN & Device Management ▸ your Apple ID ▸ Trust."
  echo "  Or just open Fourfold on the iPad yourself."
  again || exit 0
done
say "Done: Fourfold is running on your iPad."
echo "  With a free Apple ID it opens for 7 days. Start this again to renew it, and to get the newest version."
