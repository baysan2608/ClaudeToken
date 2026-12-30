#!/usr/bin/env bash
# run.sh <sample> [--at=..] [--dist=..] : renders one sample on the software Vulkan driver into ../pics
here="$(cd "$(dirname "$0")" && pwd)"; s="$1"; shift
export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json GALLIVM_PERF=nopt XDG_DATA_HOME=/tmp/claude-0/s/257189388735/scratchpad/ud MESA_SHADER_CACHE_DIR=/tmp/claude-0/s/257189388735/scratchpad/mesa
exec flock -o /tmp/fourfold_review.lock timeout 560 xvfb-run -a -s "-screen 0 1400x800x24" /home/user/tools/godot --path "$here" --audio-driver Dummy --rendering-method mobile --fixed-fps 60 --resolution 1280x592 -s res://stage.gd -- --sample=$s --out=$here/../pics "$@"
