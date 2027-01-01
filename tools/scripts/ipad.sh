#!/usr/bin/env bash
# Puts the game on the iPad or iPhone that is connected to this Mac. One line in the Terminal, the first time and for every update:
#   bash -c "$(curl -fsSL https://raw.githubusercontent.com/baysan2608/ClaudeToken/claude/kind-noether-t8enqd/tools/scripts/ipad.sh)"
# That keeps the project in ~/Fourfold. In a copy you work in yourself: tools/scripts/ipad.sh (takes it as it is, fetches no update).
#
# What only you can do comes first, and it says what: Xcode with your Apple ID (a free one will do, the app then opens for 7 days), the
# iPad on its cable with Developer Mode on. Then it works alone: it fetches the game (170 MB), Godot and its iOS template if they are missing (370 MB),
# exports, builds, signs, installs and starts. What it cannot do it leaves to Xcode, and says what to press.
# If the line breaks off, start it again: what is already here is not fetched twice.
# None of the Mac's settings are changed, its choice of Xcode included.
#   TEAM=ABCDE12345   another team     XCODE=/path/to/Xcode.app   another Xcode     DIR=<folder>   instead of ~/Fourfold
# Macs have an old bash (3.2). Has put the game on an iPad Pro from a Mac with Xcode 27.3.
set -uo pipefail
REPO="https://github.com/baysan2608/ClaudeToken.git"
RAW="https://raw.githubusercontent.com/baysan2608/ClaudeToken"
BRANCH="claude/kind-noether-t8enqd"
VER="4.7.2"
GET="https://github.com/godotengine/godot/releases/download/$VER-stable"
GODOT_SIZE=170622178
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
# A stretch of a big file in pieces of 4 MB, eight at a time. On a slow line that is several times as fast as one piece, and when the line
# breaks off, what is in stays in: the next start goes on from there.
PIECE='
[[ -e "$4.in" ]] && exit 0
want=$(($3 - $2 + 1))
for try in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
  have=0; [[ -f "$4" ]] && have=$(($(wc -c <"$4")))
  if ((have > want)); then rm -f "$4"; have=0; fi
  if ((have < want)); then
    curl -fsL --connect-timeout 20 --speed-limit 300 --speed-time 45 -r "$(($2 + have))-$3" "$1" >>"$4" || sleep 2
    have=$(($(wc -c <"$4")))
  fi
  if ((have == want)); then : >"$4.in"; set -- *.in; printf "\r  %s of %s pieces " "$#" "$COUNT"; exit 0; fi
done
exit 255' # 255: xargs gives up at once
pieces() { # address, first byte, last byte, file
  local dir="$4.pieces" size=4194304
  [[ -f "$4" ]] && (( $(wc -c <"$4") == $3 - $2 + 1 )) && return 0       # all here since last time: whoever finds it wrong deletes it
  mkdir -p "$dir" || return 1
  (
    cd "$dir" || exit 1
    export COUNT=$((($3 - $2) / size + 1))
    for ((i = 0; i < COUNT; i++)); do
      from=$(($2 + i * size)); to=$((from + size - 1))
      printf '%s %s %s p%04d\n' "$1" "$from" "$((to < $3 ? to : $3))" "$i"
    done | xargs -P 8 -n 4 "$BASH" -c "$PIECE" _
  ) || { echo; return 1; }
  echo
  cat "$dir"/p???? >"$dir/all" && mv "$dir/all" "$4" && rm -rf "$dir"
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
# Only the newest state, and of that only what the app is made of: documents and source art stay on GitHub (git sparse-checkout disable gets them).
# First the list of files, which is small, then their contents in small parts, six at a time. GitHub closes a slow line after about ten
# minutes, and git cannot go on with a download that broke off: in one go the game never arrived at 100 KB/s.
PART='
for try in 1 2; do
  if git -C "$ROOT" -c http.version=HTTP/1.1 -c http.lowSpeedLimit=300 -c http.lowSpeedTime=60 -c fetch.negotiationAlgorithm=noop -c gc.auto=0 \
    -c maintenance.auto=false fetch -q --no-tags --no-write-fetch-head --filter=blob:none --stdin origin <"$1" 2>"$1.log"; then
    mv "$1" "$1.in"; : >failed; set -- *.in; printf "\r  %s of %s parts " "$#" "$COUNT"; exit 0
  fi
  sleep 2
done
echo "$1" >>failed
(($(wc -l <failed) < 12)) || exit 255' # twelve in a row: this round is given up. What is still missing is asked for again, in smaller parts
missing() { # the files of a state whose contents are not here yet, by hash: so the big ones do not end up in one part
  local want
  if [[ "$(git -C "$ROOT" config core.sparseCheckout)" == true ]]; then
    want="$(git -C "$ROOT" ls-tree "$1" && git -C "$ROOT" ls-tree -r "$1" game tools)" || return 1       # the top folder's own files too
  else
    want="$(git -C "$ROOT" ls-tree -r "$1")" || return 1
  fi
  git -C "$ROOT" rev-list --objects --missing=print "$1^{tree}" | sed -n 's/^?//p' | sort | comm -12 - <(awk '{print $3}' <<<"$want" | sort -u)
}
get_files() { # state
  local dir size blob path
  dir="$(git -C "$ROOT" rev-parse --absolute-git-dir)/parts" || return 1
  for size in 20 4; do
    rm -rf "$dir"
    mkdir -p "$dir" && missing "$1" >"$dir/list" || return 1
    [[ -s "$dir/list" ]] || break
    (
      cd "$dir" && split -l "$size" -a 4 list p && rm list || exit 1
      set -- p*
      export ROOT COUNT=$#
      printf '%s\n' "$@" | xargs -P 6 -n 1 "$BASH" -c "$PART" _ 2>/dev/null
    ) || [[ $size == 20 ]] || { echo; cat "$dir"/*.log 2>/dev/null | tail -1; return 1; }
    echo
  done
  for blob in $(missing "$1"); do       # too big for this line even so: from its own address, in pieces
    path="$(git -C "$ROOT" ls-tree -r "$1" | awk -F '\t' -v b="$blob" 'index($1, b) {print $2; exit}')"
    path="$RAW/$(git -C "$ROOT" rev-parse "$1")/$path"
    size="$(curl -fsIL --connect-timeout 20 --retry 4 "$path" | tr -d '\r' | awk 'tolower($1) == "content-length:" {n = $2} END {print n + 0}')"
    (( ${size:-0} > 0 )) && pieces "$path" 0 $((size - 1)) "$dir.$blob" || return 1
    path="$(git -C "$ROOT" hash-object -w --no-filters "$dir.$blob")"
    rm -f "$dir.$blob"
    [[ "$path" == "$blob" ]] || return 1
  done
  [[ -z "$(missing "$1")" ]] && rm -rf "$dir"
}
get_project() { # 0 it is the newest state, 1 there is work of the owner's own in it, 2 it could not be fetched
  ROOT="$1"
  local git mark head had changes try new="refs/fourfold/new"
  [[ -e "$ROOT" ]] || { mkdir -p "$ROOT/.git" && : >"$ROOT/.git/unfinished"; } || return 2
  ROOT="$(cd "$ROOT" && pwd)" || return 1
  # The mark: empty while the first fetch is not complete, not empty while the files are being changed. Without it, a copy that was cut short
  # would look like the owner's own work.
  if [[ -e "$ROOT/.git/unfinished" ]] && ! git --git-dir="$ROOT/.git" rev-parse -q --verify HEAD >/dev/null 2>&1; then
    say "Fetching the game into $ROOT (about 170 MB)"
    git init -q "$ROOT" && git -C "$ROOT" symbolic-ref HEAD "refs/heads/$BRANCH" && git -C "$ROOT" config remote.origin.url "$REPO" &&
      git -C "$ROOT" config remote.origin.fetch "+refs/heads/$BRANCH:refs/remotes/origin/$BRANCH" &&
      git -C "$ROOT" sparse-checkout set --cone game tools || return 2
    git="$ROOT/.git"; mark="$git/unfinished"
  else
    git="$(git -C "$ROOT" rev-parse --absolute-git-dir 2>/dev/null)" || return 1
    mark="$git/unfinished"
    [[ "$(git -C "$ROOT" symbolic-ref --short HEAD 2>/dev/null)" == "$BRANCH" ]] || return 1
    head="$(git -C "$ROOT" rev-parse HEAD)"
    had="$(git -C "$ROOT" rev-parse -q --verify "refs/remotes/origin/$BRANCH")"
    [[ "$head" == "$had" || "$head" == "$(git -C "$ROOT" rev-parse -q --verify "$new")" ]] || return 1       # commits of the owner's own
    # What is fetched below leaves gaps in a full copy, and git's cleaning up does not mind other branches then: hands off.
    [[ "$(git -C "$ROOT" config remote.origin.promisor)" == true ||
      -z "$(git -C "$ROOT" for-each-ref --format='%(refname)' refs/heads refs/stash | grep -vxF "refs/heads/$BRANCH")" ]] || return 1
    if [[ ! -s "$mark" ]]; then
      rm -f "$mark"
      changes="$(git -C "$ROOT" status --porcelain --untracked-files=all | grep -vE '(\.import|\.uid|\.DS_Store)"?$')"       # those three come by themselves
      # An export writes project.godot anew: another order, and without what is Godot's default. Nothing in it is new then.
      if [[ "$changes" == " M game/project.godot" && -z "$(grep -vE '^(;|$)' "$ROOT/game/project.godot" |
        grep -vxF -f <(git -C "$ROOT" show HEAD:game/project.godot | grep .))" ]]; then
        git -C "$ROOT" checkout -q -- game/project.godot && changes=""
      fi
      [[ -z "$changes" ]] || return 1
    fi
    say "Fetching what is new into $ROOT"
  fi
  find "$git" -maxdepth 1 -name '*.lock' -mmin +5 -delete       # left by a git that was killed
  for try in 1 2 3; do
    git -C "$ROOT" fetch -q --no-tags --depth 1 --refmap= --filter=blob:none origin "+refs/heads/$BRANCH:$new" 2>"$git/fetch.log" && break
    [[ $try == 3 ]] && { cat "$git/fetch.log"; return 2; }
    sleep 3
  done
  get_files "$new" && echo changing >"$mark" && git -C "$ROOT" reset -q --hard "$new" &&
    git -C "$ROOT" update-ref "refs/remotes/origin/$BRANCH" "$new" && rm -f "$mark" || return 2
}
if [[ -z "$ROOT" ]]; then
  agree
  trap 'echo; exit 130' INT       # or Ctrl-C would only end the fetching, and it went on with an old state
  DIR="${DIR:-$HOME/Fourfold}"
  get_project "$DIR"; GOT=$?
  if [[ $GOT == 1 ]]; then       # never touch work of the owner's own: take a second folder
    echo "$DIR stays as it is: there is work of its own in it. Using $DIR-latest instead."
    get_project "$DIR-latest"; GOT=$?
  fi
  if [[ $GOT != 0 ]]; then
    [[ -f "$ROOT/tools/scripts/ipad.sh" && ! -e "$ROOT/.git/unfinished" ]] ||
      stop "The game could not be fetched completely. Start this again: it goes on from where it stopped."
    [[ $GOT == 1 ]] && echo "$ROOT is not brought up to date: there is work of its own in it too." || echo "What is new could not be fetched."
    echo "Going on with what is in $ROOT."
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
  g="$MAC/godot-$VER.zip"
  pieces "$GET/Godot_v$VER-stable_macos.universal.zip" 0 $((GODOT_SIZE - 1)) "$g" || return 1
  echo "$GODOT_SUM  $g" | shasum -a 512 -c - >/dev/null 2>&1 || { rm -f "$g"; return 1; }
  unzip -qo "$g" -d "$MAC" && rm -f "$g"
  export GODOT_BIN="$MAC/Godot.app/Contents/MacOS/Godot"
  is_godot "$GODOT_BIN"
}
get_godot || stop "Godot could not be fetched. Start this again: it goes on from where it stopped. Or get $VER from godotengine.org and put it into Applications."

# Godot's templates for all systems are one file of 1.3 GB. The one for iOS is a stretch of 200 MB in it: with the head and the tail of a
# .gz file around that stretch, gunzip unpacks it.
get_template() {
  local dir="$HOME/Library/Application Support/Godot/export_templates/$VER.stable" part="$MAC/template-$VER.part" size
  size="$(wc -c 2>/dev/null <"$dir/ios.zip")"
  (( ${size:-0} == 202976946 )) && return 0
  say "Fetching Godot's template for iOS (200 MB)"
  mkdir -p "$dir"
  pieces "$GET/Godot_v$VER-stable_export_templates.tpz" 447028165 645471036 "$part" || return 1
  { printf '\037\213\010\000\000\000\000\000\000\003'; cat "$part"; printf '\065\363\227\064\262\056\031\014'; } | gunzip >"$MAC/ios.zip"
  echo "$TEMPLATE_SUM  $MAC/ios.zip" | shasum -a 512 -c - >/dev/null 2>&1 || { rm -f "$part" "$MAC/ios.zip"; return 1; }
  mv "$MAC/ios.zip" "$dir/ios.zip" && printf '%s\n' "$VER.stable" >"$dir/version.txt" && rm -f "$part"
}
get_template || stop "The template could not be fetched. Start this again: it goes on from where it stopped. Or in Godot: Editor ▸ Manage Export Templates ▸ Download."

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
