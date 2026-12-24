#!/usr/bin/env bash
# Rebuild the Linux cloud toolchain (idempotent; not needed on a Mac).
#   tools/scripts/setup_cloud.sh              Godot + export templates + class docs + Vulkan (lavapipe) + Blender bpy + numpy/scipy
#   SKIP_TEMPLATES=1 tools/scripts/setup_cloud.sh   leave out the 1.3 GB iOS export templates
set -euo pipefail
VER=4.7.2
BPY_VER=4.5.14
T="${FOURFOLD_TOOLS:-/home/user/tools}"
BASE="https://github.com/godotengine/godot/releases/download/${VER}-stable"
GODOT_SHA=9aa00f7a605200940bce3027a567b782f49bd8e940dd06ae9e987bd65aee1b1467edd56ed84fcdcbdd44354bf613bdbb4e5d2913e925850368e150c59ed54c65
TPL_SHA=ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079
mkdir -p "$T/dl"

fetch() { # url sha512 out
  if ! echo "$2  $3" | sha512sum -c --status 2>/dev/null; then
    curl -fL --retry 4 --retry-delay 3 -sS -o "$3" "$1"
    echo "$2  $3" | sha512sum -c --status || { echo "checksum mismatch: $3" >&2; exit 1; }
  fi
}

if [[ ! -e /usr/share/vulkan/icd.d/lvp_icd.json ]] || ! command -v xvfb-run >/dev/null; then
  apt-get update -qq || true
  DEBIAN_FRONTEND=noninteractive apt-get install -y -qq mesa-vulkan-drivers libvulkan1 xvfb xauth unzip \
    libxcursor1 libxinerama1 libxrandr2 libxi6 libgl1 libxkbcommon0 libsm6 libxxf86vm1 libxfixes3 >/dev/null
  if [[ ! -e /usr/share/vulkan/icd.d/lvp_icd.json ]]; then # newer Mesa names the file by architecture
    ln -sf "$(ls /usr/share/vulkan/icd.d/lvp_icd*.json | head -1)" /usr/share/vulkan/icd.d/lvp_icd.json
  fi
fi

if [[ ! -x "$T/godot" ]]; then
  fetch "$BASE/Godot_v${VER}-stable_linux.x86_64.zip" "$GODOT_SHA" "$T/dl/godot.zip"
  unzip -qo "$T/dl/godot.zip" -d "$T/dl/godot"
  install -m 755 "$T/dl/godot/Godot_v${VER}-stable_linux.x86_64" "$T/godot"
fi
if [[ ! -e "$T/doc/doc/classes/EditorExportPlatformIOS.xml" ]]; then # full class docs (with descriptions) from the matching source tag
  mkdir -p "$T/dl/src" "$T/doc/doc/classes"
  curl -fL --retry 4 -sS -o "$T/dl/src.tgz" "https://codeload.github.com/godotengine/godot/tar.gz/refs/tags/${VER}-stable"
  tar -xzf "$T/dl/src.tgz" -C "$T/dl/src" --strip-components=1 --wildcards '*/doc/classes/*' '*/doc_classes/*'
  find "$T/dl/src" -name '*.xml' -exec cp {} "$T/doc/doc/classes/" \;
  rm -rf "$T/dl/src.tgz" "$T/dl/src"
fi

TPL="$HOME/.local/share/godot/export_templates/${VER}.stable"
if [[ -z "${SKIP_TEMPLATES:-}" && ! -e "$TPL/ios.zip" ]]; then
  fetch "$BASE/Godot_v${VER}-stable_export_templates.tpz" "$TPL_SHA" "$T/dl/templates.tpz"
  mkdir -p "$TPL"
  unzip -qoj "$T/dl/templates.tpz" templates/ios.zip templates/version.txt -d "$TPL"
  rm -f "$T/dl/templates.tpz"
fi

if ! "$T/bpyenv/bin/python" -c 'import bpy, numpy, scipy' >/dev/null 2>&1; then
  python3.11 -m venv "$T/bpyenv" 2>/dev/null || uv venv --python 3.11 --seed "$T/bpyenv"
  "$T/bpyenv/bin/python" -m pip install -q "bpy==${BPY_VER}" numpy scipy pillow --extra-index-url https://download.blender.org/pypi/
fi

echo "godot:   $("$T/godot" --version)"
echo "docs:    $(ls "$T/doc/doc/classes" 2>/dev/null | wc -l) classes"
echo "ios tpl: $([[ -e "$TPL/ios.zip" ]] && echo yes || echo no)"
"$T/bpyenv/bin/python" -c 'import bpy,numpy,scipy;print("bpy:    ",bpy.app.version_string,"numpy",numpy.__version__,"scipy",scipy.__version__)'
