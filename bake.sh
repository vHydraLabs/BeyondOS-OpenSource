#!/bin/sh
set -eu
cd "$(dirname "$0")"
qsb_bin=${QSB:-/usr/lib/qt6/bin/qsb}
output=${1:-.}
for shader in glass.vert warp.vert
do
    "$qsb_bin" --glsl "100 es,120,330" --msl 12 -b -o "$output/$shader.qsb" "$shader"
done
for shader in glass.frag blur.frag island.frag weather.frag edge.frag fade.frag avatar.frag roundcard.frag reveal.frag warp.frag blob.frag shine.frag
do
    "$qsb_bin" --glsl "100 es,120,330" --msl 12 -o "$output/$shader.qsb" "$shader"
done
