# shellcheck shell=bash
# Sourced by the tests of the device harness and of the capture command: a
# fake Miyoo Mini Plus. A folder stands in for its filesystem, files for the
# framebuffer and the input device, and fakes for the commands that start
# and end programs and mount overlays.

HARNESS=$ROOT/tools/device/harness.sh

# The input_event codes of the keys the tests press.
KEY_A=57
KEY_B=29

# fake_device [<program>]: the device at its menu. When MainUI is ended,
# runtime.sh "starts" the program; it ends on SIGTERM, or on the key whose
# code is in $sandbox/exit-key, unless $sandbox/deaf says it ignores both.
fake_device() {
	program=${1:-demo}
	root=$sandbox/root
	state=$sandbox/state
	mkdir -p "$state" "$root/tmp" "$root/proc/4242" "$root/fbsys" \
		"$root/mnt/SDCARD/.tmp_update/config" "$root/mnt/SDCARD/.tmp_update/onionVersion" \
		"$root/mnt/SDCARD/Themes/Plain/skin" "$root/mnt/SDCARD/App/Demo" "$root/customer/app"
	echo '{"theme": "/mnt/SDCARD/Themes/Plain/", "volume": 7}' > "$root/mnt/SDCARD/system.json"
	echo flag > "$root/mnt/SDCARD/.tmp_update/config/.showRecents"
	echo 4.4.0 > "$root/mnt/SDCARD/.tmp_update/onionVersion/version.txt"
	echo skin > "$root/mnt/SDCARD/Themes/Plain/skin/background.png"
	echo font > "$root/customer/app/Exo.ttf"
	echo ./demo > "$root/mnt/SDCARD/App/Demo/launch.sh"
	echo 354 > "$root/tmp/deviceModel"
	echo 87 > "$root/tmp/percBat"
	echo the binary > "$root/proc/4242/exe"
	echo "123.45 0" > "$sandbox/uptime"
	: > "$sandbox/event"
	# Two pixels by two rows, double-buffered: the visible buffer is the
	# second, rows 2 and 3.
	printf 'row0row0row1row1row2row2row3row3' > "$root/fb"
	echo 32 > "$root/fbsys/bits_per_pixel"
	echo 8 > "$root/fbsys/stride"
	echo 0,2 > "$root/fbsys/pan"
	echo "$program" > "$state/program"

	fake fbset <<- 'EOF'
		#!/bin/sh
		echo "mode \"2x2-60\""
		echo "    geometry 2 2 2 4 32"
	EOF
	fake sleep <<- EOF
		#!/bin/sh
		$RECORD
	EOF
	fake killall <<- EOF
		#!/bin/sh
		$RECORD
		[ "\$1" = -TERM ] || exit 0
		if [ "\$2" = MainUI ]; then
			touch "$state/mainui-down"
			touch "$state/running-\$(cat "$state/program")"
		elif [ ! -e "$sandbox/deaf" ]; then
			rm -f "$state/running-\$2"
		fi
	EOF
	fake kill <<- EOF
		#!/bin/sh
		$RECORD
		[ "\$1" = -TERM ] && [ ! -e "$sandbox/deaf" ] && rm -f "$state"/running-*
		exit 0
	EOF
	fake pidof <<- EOF
		#!/bin/sh
		if [ "\$1" = MainUI ]; then
			[ -e "$root/tmp/onion-capture/hold/released" ] && rm -f "$state/mainui-down"
			[ ! -e "$state/mainui-down" ] && echo 1000
			exit
		fi
		if [ -e "$sandbox/exit-key" ] && [ ! -e "$sandbox/deaf" ] &&
			od -An -tu1 -v "$sandbox/event" | tr -s ' \n' '  ' | grep -q " 1 0 \$(cat "$sandbox/exit-key") 0 1 0 0 0"; then
			rm -f "$state/running-\$1"
		fi
		[ -e "$state/running-\$1" ] && echo 4242
	EOF
	fake mount <<- EOF
		#!/bin/sh
		$RECORD
	EOF
	fake umount <<- EOF
		#!/bin/sh
		$RECORD
	EOF
	fake axp <<- EOF
		#!/bin/sh
		echo "status:\$(cat "$sandbox/axp" 2> /dev/null || echo 00)"
	EOF
}

harness() {
	H_ROOT=$root H_FB=$root/fb H_FBSYS=/fbsys H_EVENT=$sandbox/event H_UPTIME=$sandbox/uptime \
		PATH="$sandbox/bin:$TESTS_DIR/fakes:/usr/bin:/bin:/sbin" ${H_SHELL:-sh} "$HARNESS" "$@"
}

