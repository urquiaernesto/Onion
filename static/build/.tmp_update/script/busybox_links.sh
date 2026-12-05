#!/bin/sh
# busybox_links.sh <busybox> <dir> <log>: links every applet of Onion's
# BusyBox into <dir>, a folder in /tmp, and exits 0 only when every link is
# there: runtime.sh puts <dir> first in PATH then, and only then (ADR 0006).
# The SD card is FAT32 and has no symlinks, so the links live in RAM.
# BusyBox's own --install links each applet to the binary by its absolute
# path, in one process.
#
# The links are made afresh every time, in a staging folder next to <dir>,
# and that folder takes the place of <dir> only once every check below has
# passed: a link left from an earlier run (of another BusyBox) never outlives
# a good run, and <dir> is never partial, so a shell that kept the PATH of an
# earlier good run finds a full set of links or none. A failed install
# deletes the staging folder and leaves <dir> as it was.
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

stage=
# remove <path>: removes a folder of links and files, or a symlink or file
# in its place. A symlink is never followed: only the symlink goes, never
# what it points to. Fails when <path> is still there.
remove() {
	if [ -L "$1" ] || [ ! -d "$1" ]; then
		rm -f "$1"
	else
		for entry in "$1"/* "$1"/.[!.]*; do
			if [ -L "$entry" ] || [ -f "$entry" ]; then
				rm -f "$entry"
			fi
		done
		rmdir "$1" 2> /dev/null
	fi
	[ ! -e "$1" ] && [ ! -L "$1" ]
}

# failed <why>: logs why the install failed, deletes the staging folder, and
# fails.
failed() {
	[ -z "$stage" ] || remove "$stage"
	mkdir -p "${log%/*}"
	echo "busybox --install into $dir failed: $1" > "$log"
	exit 1
}

# The staging folder, by this process's id; one left by an earlier run that
# had the same id goes first.
remove "$dir.new.$$" || failed "could not remove $dir.new.$$"
mkdir "$dir.new.$$" 2> /dev/null || failed "could not make $dir.new.$$"
stage=$dir.new.$$

status=0
error=$("$busybox" --install -s "$stage" 2>&1) || status=$?
[ "$status" -eq 0 ] || failed "exit $status: $error"
[ -z "$error" ] || failed "$error"

status=0
applets=$("$busybox" --list) || status=$?
[ "$status" -eq 0 ] || failed "busybox --list exit $status"
[ -n "$applets" ] || failed "busybox --list named no applet"

missing=
for applet in $applets; do
	[ -L "$stage/$applet" ] || missing="$missing $applet"
done
[ -z "$missing" ] || failed "no link for:$missing"

# Onion's own tools win over an applet of the same name (Onion ships its own
# wget, for one): each name in Onion's bin folder loses its link, if it has
# one. Only links are removed, never a file or a folder. A link that stays
# is a failed install: the applet would win over Onion's tool.
for entry in "${busybox%/*}"/*; do
	link=$stage/${entry##*/}
	if [ -L "$link" ]; then
		rm -f "$link" && [ ! -L "$link" ] || failed "could not remove $link"
	fi
done

# The swap: the old <dir> moves aside (one rename), the staging folder takes
# its name (one more), and only then does the old one go. In between there is
# no <dir>, and a shell with it in PATH finds the Stock firmware's applets.
# An old folder that cannot go stays aside: it is in no PATH. When the
# staging folder cannot take its name, the old folder moves back, so a
# failed run leaves <dir> as it was; if even that fails, the log says so and
# the old folder stays aside, whole.
old=$dir.old.$$
aside=
if [ -e "$dir" ] || [ -L "$dir" ]; then
	remove "$old" && mv "$dir" "$old" || failed "could not move $dir aside"
	aside=1
fi
if ! mv "$stage" "$dir"; then
	why="could not move $stage to $dir"
	if [ -n "$aside" ] && ! mv "$old" "$dir"; then
		why="$why, nor $old back: it is kept there"
	fi
	failed "$why"
fi
stage=
remove "$old"

rm -f "$log"
exit 0
