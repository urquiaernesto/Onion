#!/bin/bash
# usage: shot.sh <name>  — grab the console's visible framebuffer as <name>.png
S=$(dirname "$0"); n=$1
"$S/dev.sh" 'y=$(cut -d, -f2 /sys/class/graphics/fb0/pan); echo BEGIN; dd if=/dev/fb0 bs=2560 skip=$y count=480 2>/dev/null | gzip -1 | base64; echo END' | tr -d '\r' | sed -n '/^BEGIN$/,/^END$/p' | sed '1d;$d' | base64 -d | gunzip > "$S/$n.fb" || exit 1
"${FRAMES:-target/release/frames}" png --width 640 --height 480 --stride 2560 "$S/$n.fb" "$S/$n.png" && rm "$S/$n.fb" && echo "$S/$n.png"
