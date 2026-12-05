#!/bin/sh
# busybox_links.sh <busybox> <dir> <log>: links every applet of Onion's
# BusyBox into <dir>, a folder in /tmp, and exits 0 only when every link is
# there: runtime.sh puts <dir> first in PATH then, and only then (ADR 0006).
# The SD card is FAT32 and has no symlinks, so the links live in RAM.
# BusyBox's own --install links each applet to the binary by its absolute
# path, in one process.
#
# <dir> is made afresh every time: a link left from an earlier run (of
# another BusyBox, or of an install that failed) never outlives it.
#
# BusyBox's --install goes on past a link it cannot make (a full /tmp), says
# so on stderr and still exits 0. So the install counts as failed when it
# exits non-zero, prints anything, or leaves out an applet that
# `busybox --list` names; when `busybox --list` fails or names nothing; and
# when the link of a name in Onion's bin folder cannot be removed. A failed
# install writes why to <log>, a file in Onion's logs folder, and exits 1:
# boot goes on with the Stock firmware's applets. A good one removes an old
# <log>. A package without the BusyBox (an
# older SD card's bin folder) links nothing, logs nothing and exits 1.

busybox=$1
dir=$2
log=$3

[ -f "$busybox" ] || exit 1

# failed <why>: logs why the install failed, and fails.
failed() {
	mkdir -p "${log%/*}"
	echo "busybox --install into $dir failed: $1" > "$log"
	exit 1
}

# The folder afresh: its links and files go, then the folder; a folder that
# cannot go, or be made again, is a failed install. A <dir> that is itself a
# symlink is never followed: only the symlink goes, never what it points to.
if [ -L "$dir" ]; then
	rm -f "$dir" || failed "could not remove the symlink $dir"
elif [ -d "$dir" ]; then
	for entry in "$dir"/* "$dir"/.[!.]*; do
		if [ -L "$entry" ] || [ -f "$entry" ]; then
			rm -f "$entry"
		fi
	done
	rmdir "$dir" 2> /dev/null || failed "could not empty $dir"
fi
mkdir "$dir" 2> /dev/null || failed "could not make $dir"

status=0
error=$("$busybox" --install -s "$dir" 2>&1) || status=$?
[ "$status" -eq 0 ] || failed "exit $status: $error"
[ -z "$error" ] || failed "$error"

status=0
applets=$("$busybox" --list) || status=$?
[ "$status" -eq 0 ] || failed "busybox --list exit $status"
[ -n "$applets" ] || failed "busybox --list named no applet"

missing=
for applet in $applets; do
	[ -L "$dir/$applet" ] || missing="$missing $applet"
done
[ -z "$missing" ] || failed "no link for:$missing"

# Onion's own tools win over an applet of the same name (Onion ships its own
# wget, for one): each name in Onion's bin folder loses its link, if it has
# one. Only links are removed, never a file or a folder. A link that stays
# is a failed install: the applet would win over Onion's tool.
for entry in "${busybox%/*}"/*; do
	link=$dir/${entry##*/}
	if [ -L "$link" ]; then
		rm -f "$link" && [ ! -L "$link" ] || failed "could not remove $link"
	fi
done

rm -f "$log"
exit 0
