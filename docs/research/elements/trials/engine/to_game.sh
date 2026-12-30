#!/usr/bin/env bash
# copies the samples into a checkout of the game as res://el/
W=$1; P="$(cd "$(dirname "$0")" && pwd)"; mkdir -p $W/el; cd $P
for d in shaders water fire bake; do rm -rf $W/el/$d; mkdir -p $W/el/$d; done
cp shaders/*.gdshader* $W/el/shaders/; cp water/*.g* fire/*.g* $W/el/water/ 2>/dev/null; cp fire/*.glsl $W/el/fire/; cp bake/*.bin $W/el/bake/; cp *.gd $W/el/
rm -f $W/el/stage.gd $W/el/*/*.uid $W/el/*/*.import; sed -i 's#res://\(shaders\|water\|fire\|bake\)#res://el/\1#g' $W/el/*.gd $W/el/*/*.g*; sed -i '/^class_name/d' $W/el/water/live_water.gd
