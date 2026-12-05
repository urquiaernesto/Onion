#!/bin/sh
# busybox_links.sh <busybox> <dir> <log>: links every applet of Onion's
# BusyBox into <dir>, a folder in /tmp, which runtime.sh then puts first in
# PATH (ADR 0006). The SD card is FAT32 and has no symlinks, so the links live
# in RAM and are made again at every boot. BusyBox's own --install links each
# applet to the binary by its absolute path, in one process.
#
# When --install fails, its error goes to <log>, a file in Onion's logs
# folder, and boot goes on with the Stock firmware's applets. A package
# without the BusyBox (an older SD card's bin folder) links nothing and logs
# nothing.

busybox=$1
dir=$2
log=$3

[ -f "$busybox" ] || exit 0

mkdir -p "$dir"
if error=$("$busybox" --install -s "$dir" 2>&1); then
	rm -f "$log"
else
	status=$?
	mkdir -p "${log%/*}"
	echo "busybox --install failed (exit $status): $error" > "$log"
fi

# Onion's own tools win over an applet of the same name (Onion ships its own
# wget, for one): each name in Onion's bin folder loses its link, if it has
# one. Only links are removed, never a file or a folder.
for entry in "${busybox%/*}"/*; do
	link=$dir/${entry##*/}
	if [ -L "$link" ]; then
		rm -f "$link"
	fi
done
exit 0
