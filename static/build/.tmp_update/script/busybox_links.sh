#!/bin/sh
# busybox_links.sh <busybox> <dir>: links every applet of Onion's BusyBox
# into <dir>, a folder in /tmp, which runtime.sh then puts first in PATH
# (ADR 0006). The SD card is FAT32 and has no symlinks, so the links live in
# RAM and are made again at every boot. BusyBox's own --install links each
# applet to the binary by its absolute path, in one process.

busybox=$1
dir=$2

mkdir -p "$dir"
"$busybox" --install -s "$dir" 2> /dev/null

# Onion's own tools win over an applet of the same name (Onion ships its own
# wget, for one). The names are gathered by the shell and removed by one rm,
# without -r: an entry of the bin folder that is a folder matches no link.
set --
for entry in "${busybox%/*}"/*; do
	set -- "$@" "$dir/${entry##*/}"
done
rm -f "$@" 2> /dev/null
exit 0
