#!/usr/bin/env bash
# the same ways of drawing in the real court: before (old) and after
W=/home/user/wt/el_engine; P=/home/user/ClaudeToken/build/scratch/el/proof_engine
export FOURFOLD_USERDATA=/home/user/ClaudeToken/build/scratch/ud_engine
$P/samples/to_game.sh $W/game
exec $W/tools/scripts/godot.sh --render --fixed-fps 60 --resolution 1280x592 -s res://tests/vfx/el_stage.gd -- --scenario=duel_tide --settle=4.4 --cues=$(cat $P/samples/cues.txt) --out=$P/pics/game
