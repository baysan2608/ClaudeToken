#!/bin/bash
# duel.sh <outdir> <scenario> <at> <size> <slot> [extra]
R=/home/user/ClaudeToken; o=$1 s=$2 at=$3 z=$4 u=$5; shift 5
FOURFOLD_USERDATA=$R/build/ud$u timeout 900 $R/tools/scripts/godot.sh --render --resolution $z --fixed-fps 60 -s res://dev/duel_stills.gd -- --scenario=$s --at=$at --out=$o "$@" > $o.log 2>&1
