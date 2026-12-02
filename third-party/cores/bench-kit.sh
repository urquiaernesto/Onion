#!/bin/bash
# Lays out the folder device-bench.sh runs in, for the root of the SD card.
#
#   bench-kit.sh <core> <matrix> <content dir> [<variant>...]
#
# <matrix> has one line per game, `<game> <frames> <content> <state or ->`,
# with the paths relative to <content dir>; a line starting with # is a
# comment. A content file in a folder of its own takes that whole folder
# along, so a disc image's .cue reaches the device with its tracks.
#
# The variants are A, the file Onion ships, and the given ones of
# build/out/<core>/ (default: all). The kit is build/bench-kit/cores-bench/:
# copy that folder to /mnt/SDCARD/ and start device-bench.sh as its header says.

set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)

[ $# -ge 3 ] || {
	sed -n '4p' "$0" >&2
	exit 2
}
core=$1 matrix=$2 content=$3
shift 3
variants=("$@")
if [ ${#variants[@]} -eq 0 ]; then
	for dir in "$here/build/out/$core"/[A-Z]; do
		[ -f "$dir/${core}_libretro.so" ] && variants+=("$(basename "$dir")")
	done
fi

kit=$here/build/bench-kit/cores-bench
rm -rf "$kit"
mkdir -p "$kit/variants/A" "$kit/content"

cp "$root/static/build/RetroArch/.retroarch/cores/${core}_libretro.so" "$kit/variants/A/"
for variant in ${variants[@]+"${variants[@]}"}; do
	[ "$variant" != A ] || continue
	mkdir -p "$kit/variants/$variant"
	cp "$here/build/out/$core/$variant/${core}_libretro.so" "$kit/variants/$variant/"
done

# The matrix, with each file copied next to it under content/.
while read -r game frames file state; do
	case $game in '' | '#'*) continue ;; esac
	folder=$(dirname "$file")
	mkdir -p "$kit/content/$folder"
	if [ "$folder" = . ]; then
		cp "$content/$file" "$kit/content/$file"
	else
		cp -R "$content/$folder/." "$kit/content/$folder/"
	fi
	if [ "$state" != - ]; then
		mkdir -p "$kit/content/$(dirname "$state")"
		cp "$content/$state" "$kit/content/$state"
		state=content/$state
	fi
	echo "$game $frames content/$file $state"
done < "$matrix" > "$kit/matrix.txt"

cp "$here/device-bench.sh" "$kit/"
echo 1200 > "$kit/cpuclock.txt"

# Appended to RetroArch's own configuration for every run: no frame or audio
# pacing, and nothing written outside the kit.
cat > "$kit/bench.cfg" << 'EOF'
audio_sync = "false"
video_vsync = "false"
fps_show = "false"
pause_nonactive = "false"
config_save_on_exit = "false"
savestate_auto_load = "false"
savestate_auto_save = "false"
savestate_directory = "/mnt/SDCARD/cores-bench/run/states"
savefile_directory = "/mnt/SDCARD/cores-bench/run/saves"
sort_savestates_enable = "false"
sort_savestates_by_content_enable = "false"
screenshot_directory = "/mnt/SDCARD/cores-bench/shots"
history_list_enable = "false"
content_runtime_log = "false"
content_runtime_log_aggregate = "false"
EOF

echo "$kit"
