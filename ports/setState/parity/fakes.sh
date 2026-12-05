# The device as `setState` sees it, sourced by every case. The program names
# two places by their whole path: the SD card's App folder and MainUI's state
# in /tmp. The SD card is a folder of the case's own, on the tmpfs the checks
# run on, that /mnt/SDCARD links to; both places are left clean when the case
# ends.

rm -rf /mnt/SDCARD /tmp/state.json
mkdir -p sdcard/App
ln -s "$PWD/sdcard" /mnt/SDCARD
trap 'rm -rf /mnt/SDCARD /tmp/state.json' EXIT

# app <folder>...: installs apps, each a folder under App with its
# config.json.
app() {
	local folder
	for folder in "$@"; do
		mkdir -p "sdcard/App/$folder"
		echo '{"label":"'"$folder"'","launch":"launch.sh"}' > "sdcard/App/$folder/config.json"
	done
}

# nth_app <n> [<pattern>]: the name of the nth folder that matches the
# pattern (those named app-*, when none is given), counting from 1, in the
# order the App folder gives its entries. That order is the filesystem's and
# is the one the program counts in, so a case names an app by its place and
# gets the same position on every machine.
nth_app() {
	ls -U -A sdcard/App | grep -a -- "${2:-^app-}" | sed -n "$1p"
}

# state: what MainUI would find.
state() {
	if [ -f /tmp/state.json ]; then
		cat /tmp/state.json
		echo
	elif [ -d /tmp/state.json ]; then
		echo "state.json is a directory"
	else
		echo "no state.json"
	fi
}

# run <argument>...: runs the program and shows how it ended and the state
# it left.
run() {
	local status=0
	setState "$@" || status=$?
	echo "status $status"
	state
}
