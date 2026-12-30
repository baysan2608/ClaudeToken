#!/bin/bash
# batch.sh <root> <outname> [read]   duel stills of every court and light, two at a time; then the readability numbers
R=$1 N=$2 B=/home/user/ClaudeToken/build/scratch
O=$B/ship_horizon/$N; mkdir -p $O
one() { # slot out scenario at size extra...
 u=$1 o=$2 s=$3 at=$4 z=$5; shift 5
 FOURFOLD_USERDATA=/home/user/ClaudeToken/build/ud_$N$u timeout 1500 $R/tools/scripts/godot.sh --render --resolution $z --fixed-fps 60 -s res://dev/duel_stills.gd -- --scenario=$s --at=$at --out=$O/$o "$@" > $O/$o.log 2>&1; }
A() { one a vane duel_vane 5,8,11 1280x592; one a mason duel_mason 4,7,10 1280x592; one a labstorm duel_mason 4,7,10 1280x592 --theme=storm; }
C() { one b warden duel_warden 4,7,10 1280x592; one b tide duel_tide 4,7,10 1280x592; one b ember duel_ember 4,7,10 1280x592; }
if [ "$3" != read ]; then A & C & wait; fi
RA() { for s in ember warden mason; do one a read_$s duel_$s 4.6 1280x592 --read; done;  one a read_pnight duel_ember 4.6 1280x592 --read --player; }
RB() { for s in tide vane tide_2; do one b read_$s duel_$s 4.6 1280x592 --read; done;  one b read_pdusk duel_mason 4.6 1280x592 --read --player; }
RA & RB & wait
grep -h "mean:" $O/read_*.log
