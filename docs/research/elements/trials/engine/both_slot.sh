#!/usr/bin/env bash
# the corrected quad once in the sample and once in the real court, in one turn at the queue
P=/home/user/ClaudeToken/build/scratch/el/proof_engine
export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json GALLIVM_PERF=nopt
XDG_DATA_HOME=/tmp/claude-0/s/257189388735/scratchpad/ud timeout 200 xvfb-run -a -s "-screen 0 1400x800x24" /home/user/tools/godot --path $P/samples --audio-driver Dummy --rendering-method mobile --fixed-fps 60 --resolution 1280x592 -s res://stage.gd -- --sample=live --out=$P/pics
exec bash $P/samples/game_slot.sh
