#!/bin/sh
# The device harness: runs ON the Miyoo Mini Plus, under its busybox sh, and
# takes the Reference captures of one capture script. tools/device/capture.sh
# copies it to the device and runs it over ssh; nobody needs to run it by
# hand. See docs/device-captures.md.
#
#   sh harness.sh preflight
#   sh harness.sh check <capture script>
#   sh harness.sh run <capture script> <out dir>
#
# `preflight` says what the device is and undoes what an interrupted run
# left behind. `check` reads a capture script without touching the device:
# every step is validated and logged, nothing is run. `run` runs it and
# leaves in <out dir>:
#
#   run.txt              every step, with the time since the start
#   <frame>.fb.gz        each framebuffer dump, the visible buffer only
#   input/state.txt      what the device was: version, model, battery, time
#   input/manifest.txt   "<md5> <size> <path>" of every file the program read
#   blobs/<md5>          the content of each of those files not yet captured
#   stdout, stderr, status   of a program the script runs directly
#   files/<path>         what the script keeps of the program's output
#
# A capture script is a shell script made of the steps below, written from
# the C. It is sourced by this file, so it is POSIX sh too.
#
#   program <name>          the process the script watches
#   protect <path>          bind-mounts a copy of <path> over it: the program
#                           reads the device's own file and writes the copy
#   use <path> <data>       bind-mounts the script's test data over <path>:
#                           <data> is under the program's data/ folder, or
#                           `-` for an empty folder
#   record <path> [<name>]  records the files under <path> whose name matches
#                           the pattern (all of them by default)
#   screen_inputs           protects and records what every screen reads:
#                           settings, theme, language, fonts, battery
#   launch_app <folder>     starts the app in /mnt/SDCARD/App/<folder> the
#                           way MainUI does
#   launch <dir> <command>  starts the command the same way, from <dir>
#   run <dir> <command>     runs the command in the system's environment and
#                           waits for it: its stdout, stderr and status
#   daemon <dir> <command>  ends the system's own copy of the program, starts
#                           it again from <dir>, and does it once more at the
#                           end, outside the overlays
#   pause <seconds>         waits
#   press <key>...          presses and releases each key, with a pause after
#   hold <key> <seconds>    holds a key down
#   combo <key>...          presses the keys in order, releases them in reverse
#   grab <name>             saves the framebuffer as frame <name>
#   quit <key>              ends the program with its own exit key
#   stop                    ends the program with SIGTERM
#   ended                   waits for the program to end by itself
#   keep <path>             saves <path> as the program left it
#   requires <condition>    skips the script unless the condition holds:
#                           `charging`, `file <path>`, `no-file <pattern>`
#                           (no file matches the quoted shell pattern),
#                           `model <id>`, or `setting <key> <value>` of
#                           system.json
#   list <path>             records the names and sizes of the files under
#                           <path>, not their content
#   shell <command>         runs a command on the device: to write what a
#                           program polls for, in /tmp or under an overlay
#   $data                   the folder of the script's test data on the device
#   note <text>             a line in run.txt
#
# The steps that declare inputs (protect, use, record, list, screen_inputs)
# come before every step that lets the program act or watches it: the input
# state is recorded at the first of those, before any key reaches a program
# that is already running, so it is what the program read.
#
# Keys are injected by writing each event and its SYN_REPORT straight to the
# input device. A program is ended with its exit key or SIGTERM and never
# with SIGKILL: one that will not end is reported and left alone. Nothing
# writes to the device's own data: every path a program may write is under
# an overlay, and the harness itself writes only under its work folder and
# the file MainUI reads its next command from.
#
# Every H_ variable below exists for the harness's tests, which run it
# against a fake device on the development machine.

# `local` is not POSIX, but busybox sh, dash and bash all have it.
# shellcheck disable=SC3043

H_ROOT=${H_ROOT:-}
H_WORK=${H_WORK:-/tmp/onion-capture}
H_FB=${H_FB:-/dev/fb0}
H_FBSYS=${H_FBSYS:-/sys/class/graphics/fb0}
H_EVENT=${H_EVENT:-/dev/input/event0}
H_UPTIME=${H_UPTIME:-/proc/uptime}
H_PAUSE=${H_PAUSE:-0.7}
H_HOLD=${H_HOLD:-0.1}
H_TIMEOUT=${H_TIMEOUT:-10}
H_MAINUI_TIMEOUT=${H_MAINUI_TIMEOUT:-60}

SDCARD=/mnt/SDCARD
SYSDIR=$SDCARD/.tmp_update
RUNTIME_PATH="$SYSDIR/bin:$PATH"
RUNTIME_LIBS="/lib:/config/lib:$SDCARD/miyoo/lib:$SYSDIR/lib:$SYSDIR/lib/parasyte"

# The command MainUI leaves for runtime.sh, and the marker its last line
# waits for, so that the screen a program leaves stays until it is grabbed.
CMD_TO_RUN=/tmp/cmd_to_run.sh
HOLD_DIR=$H_WORK/hold

fail() {
	echo "harness: $*" >&2
	[ -z "${out:-}" ] || log "failed: $*"
	exit 1
}

# The time since the start of the script, in seconds with two decimals.
now() {
	local t
	t=$(cut -d' ' -f1 "$H_UPTIME" | tr -d .)
	t=$((t - ${start:-$t}))
	printf '%d.%02d' $((t / 100)) $((t % 100))
}

log() {
	if [ -n "$checking" ]; then
		printf '%s\n' "$*"
	else
		printf '%s %s\n' "$(now)" "$*" >> "$out/run.txt"
	fi
}

# On the device a path is itself; under the tests it is inside H_ROOT.
dev() {
	echo "$H_ROOT$1"
}

############################################################
# Keys

# key_code <name>: the code of the key in linux/input-event-codes.h, as
# src/common/system/keymap_hw.h maps the buttons.
key_code() {
	case $1 in
		UP) echo 103 ;;
		DOWN) echo 108 ;;
		LEFT) echo 105 ;;
		RIGHT) echo 106 ;;
		A) echo 57 ;;
		B) echo 29 ;;
		X) echo 42 ;;
		Y) echo 56 ;;
		L1) echo 18 ;;
		R1) echo 20 ;;
		L2) echo 15 ;;
		R2) echo 14 ;;
		SELECT) echo 97 ;;
		START) echo 28 ;;
		MENU) echo 1 ;;
		POWER) echo 116 ;;
		VOLUP) echo 115 ;;
		VOLDOWN) echo 114 ;;
		*) return 1 ;;
	esac
}

# octal <byte>: the byte as a printf escape.
octal() {
	printf '\\%03o' "$1"
}

# event <type> <code> <value>: a struct input_event of the 32-bit ARM
# kernel, 16 bytes, as printf escapes: a zero time, which the kernel
# replaces, then type, code and value in little endian.
event() {
	printf '\\000\\000\\000\\000\\000\\000\\000\\000'
	octal $(($1 & 255))
	octal $(($1 >> 8 & 255))
	octal $(($2 & 255))
	octal $(($2 >> 8 & 255))
	octal $(($3 & 255))
	printf '\\000\\000\\000'
}

# send <key> <value>: one key event and its SYN_REPORT, in one write.
send() {
	local code
	code=$(key_code "$1") || fail "unknown key: $1"
	[ -n "$checking" ] && return
	# shellcheck disable=SC2059
	printf "$(event 1 "$code" "$2")$(event 0 0 0)" >> "$H_EVENT"
}

keys_known() {
	local key
	for key in "$@"; do
		key_code "$key" > /dev/null || fail "unknown key: $key"
	done
}

press() {
	[ $# -gt 0 ] || fail "press: which key?"
	keys_known "$@"
	acting
	local key
	for key in "$@"; do
		log "press $key"
		send "$key" 1
		nap "$H_HOLD"
		send "$key" 0
		nap "$H_PAUSE"
	done
}

hold() {
	[ $# -eq 2 ] || fail "hold: a key and the seconds"
	keys_known "$1"
	seconds "$2"
	acting
	log "hold $1 $2"
	send "$1" 1
	nap "$2"
	send "$1" 0
	nap "$H_PAUSE"
}

combo() {
	[ $# -ge 2 ] || fail "combo: two keys or more"
	keys_known "$@"
	acting
	log "combo $*"
	local key released=
	for key in "$@"; do
		send "$key" 1
		nap "$H_HOLD"
		released="$key $released"
	done
	for key in $released; do
		send "$key" 0
		nap "$H_HOLD"
	done
	nap "$H_PAUSE"
}

seconds() {
	case $1 in
		'' | *[!0-9.]* | *.*.* | .) fail "not a number of seconds: $1" ;;
	esac
}

nap() {
	[ -n "$checking" ] || sleep "$1"
}

pause() {
	[ $# -eq 1 ] || fail "pause: the seconds"
	seconds "$1"
	acting
	log "pause $1"
	nap "$1"
}

############################################################
# The program

program() {
	[ $# -eq 1 ] || fail "program: one name"
	name=$1
	log "program $1"
}

running() {
	pidof "$name" > /dev/null 2>&1
}

need_program() {
	[ -n "${name:-}" ] || fail "$1 before program"
}

# wait_until <seconds> <command...>: whether the command succeeded before
# the time ran out.
wait_until() {
	local limit=$(($1 * 5))
	shift
	while ! "$@"; do
		limit=$((limit - 1))
		[ "$limit" -gt 0 ] || return 1
		sleep 0.2
	done
}

# A program that draws and ends at once, as bootScreen, may be gone before
# it is seen: its status says it ran.
started() {
	running || [ -e "$(dev "$HOLD_DIR")/status" ]
}

not_running() {
	! running
}

mainui_running() {
	pidof MainUI > /dev/null 2>&1
}

mainui_gone() {
	! mainui_running
}

hold_released() {
	[ -e "$(dev "$HOLD_DIR")/released" ]
}

# start_as_mainui <dir> <command>: what MainUI does to start an app: it
# writes the command and ends. runtime.sh then runs it, with its own
# environment, and starts MainUI again once it returns. The command is
# followed by a wait for the harness, which keeps the last screen the
# program left until the script has grabbed it.
start_as_mainui() {
	need_program launch
	[ -z "$launched" ] || fail "a script launches one program"
	launched=1
	acting
	log "launch $2 (from $1)"
	[ -n "$checking" ] && return
	mainui_running || fail "MainUI is not running: the device is not at its menu"
	mkdir -p "$(dev "$HOLD_DIR")"
	rm -f "$(dev "$HOLD_DIR")/status" "$(dev "$HOLD_DIR")/released"
	cat > "$(dev "$CMD_TO_RUN")" <<- EOF
		cd "$1"; $2
		echo \$? > "$HOLD_DIR/status"
		while [ ! -e "$HOLD_DIR/released" ]; do sleep 0.2; done
	EOF
	killall -TERM MainUI
	wait_until "$H_TIMEOUT" started || fail "$name did not start"
	record_binary
	log "started"
}

launch_app() {
	[ $# -eq 1 ] || fail "launch_app: the folder in $SDCARD/App"
	# An app of a package the device may not have installed.
	[ -n "$checking" ] || [ -e "$(dev "$SDCARD/App/$1/launch.sh")" ] || skip "the app $1 is not installed"
	# The command MainUI writes for an app, spaces included.
	start_as_mainui "$SDCARD/App/$1" "chmod a+x ./launch.sh; LD_PRELOAD=$SDCARD/miyoo/app/../lib/libpadsp.so   ./launch.sh"
}

launch() {
	[ $# -eq 2 ] || fail "launch: a folder and a command"
	start_as_mainui "$1" "$2"
}

# The binary of the running program, by its MD5.
record_binary() {
	local pid
	pid=$(pidof "$name" | cut -d' ' -f1)
	[ -n "$pid" ] || return 0
	echo "binary $name $(md5sum < "$H_ROOT/proc/$pid/exe" 2> /dev/null | cut -d' ' -f1)" >> "$out/input/state.txt"
}

run() {
	[ $# -eq 2 ] || fail "run: a folder and a command"
	acting
	log "run $2 (from $1)"
	[ -n "$checking" ] && return
	local status=0
	(
		cd "$(dev "$1")" &&
			PATH=$RUNTIME_PATH LD_LIBRARY_PATH=$RUNTIME_LIBS exec sh -c "$2"
	) > "$out/stdout" 2> "$out/stderr" < /dev/null || status=$?
	echo "$status" > "$out/status"
	log "status $status"
}

daemon() {
	[ $# -eq 2 ] || fail "daemon: a folder and a command"
	need_program daemon
	acting
	log "daemon $2 (from $1)"
	[ -n "$checking" ] && return
	daemon_dir=$1
	daemon_command=$2
	end_daemon
	start_daemon
	wait_until "$H_TIMEOUT" running || fail "$name did not start"
	record_binary
}

start_daemon() {
	(
		cd "$(dev "$daemon_dir")" &&
			PATH=$RUNTIME_PATH LD_LIBRARY_PATH=$RUNTIME_LIBS exec sh -c "$daemon_command" > /dev/null 2>&1 < /dev/null
	) &
}

# end_daemon: SIGTERM to every copy of the program, and a wait for them.
end_daemon() {
	running || return 0
	killall -TERM "$name"
	wait_until "$H_TIMEOUT" not_running || fail "$name did not end on SIGTERM; it is left running"
}

stop() {
	need_program stop
	acting
	log "stop (SIGTERM)"
	[ -n "$checking" ] && return
	terminate
}

terminate() {
	running || return 0
	# One or more process ids, split on purpose.
	# shellcheck disable=SC2046
	env kill -TERM $(pidof "$name")
	wait_until "$H_TIMEOUT" not_running || fail "$name did not end on SIGTERM; it is left running"
}

quit() {
	[ $# -eq 1 ] || fail "quit: the exit key"
	need_program quit
	press "$1"
	[ -n "$checking" ] && return
	if wait_until "$H_TIMEOUT" not_running; then
		log "ended on $1"
	else
		log "did not end on $1"
		terminate
	fi
}

ended() {
	need_program ended
	acting
	log "ended"
	[ -n "$checking" ] && return
	wait_until "$H_TIMEOUT" not_running || fail "$name did not end by itself"
	[ ! -e "$(dev "$HOLD_DIR")/status" ] || log "status $(cat "$(dev "$HOLD_DIR")/status")"
}

############################################################
# Frames

fb_attribute() {
	cat "$(dev "$H_FBSYS")/$1" 2> /dev/null
}

grab() {
	[ $# -eq 1 ] || fail "grab: one name"
	case $1 in
		'' | *[!a-zA-Z0-9_-]*) fail "grab: a name of letters, digits, - and _: $1" ;;
	esac
	case " $grabbed " in
		*" $1 "*) fail "grab: $1 twice" ;;
	esac
	grabbed="$grabbed $1"
	acting
	[ -n "$checking" ] && { log "grab $1"; return; }
	local geometry width height stride bpp pan y
	# fbset prints "geometry <xres> <yres> <xres_virtual> <yres_virtual> <bpp>".
	geometry=$(fbset 2> /dev/null | sed -n 's/^ *geometry //p')
	width=$(echo "$geometry" | cut -d' ' -f1)
	height=$(echo "$geometry" | cut -d' ' -f2)
	bpp=$(fb_attribute bits_per_pixel)
	stride=$(fb_attribute stride)
	pan=$(fb_attribute pan)
	y=${pan#*,}
	[ -n "$width" ] && [ -n "$height" ] && [ -n "$stride" ] && [ -n "$y" ] ||
		fail "cannot read the framebuffer's geometry"
	[ "$bpp" = 32 ] || fail "a framebuffer of $bpp bits per pixel"
	dd if="$H_FB" bs="$stride" skip="$y" count="$height" 2> /dev/null |
		gzip -1 > "$out/$1.fb.gz"
	log "grab $1 width=$width height=$height stride=$stride pan=$pan battery=$(cat "$(dev /tmp/percBat)" 2> /dev/null) time=$(date +%Y-%m-%dT%H:%M:%S)"
}

############################################################
# Inputs and overlays

# The mounts the harness made, one path per line, in order.
mounts() {
	cat "$(dev "$H_WORK")/mounts" 2> /dev/null
}

overlay() {
	local path="$1" copy n
	[ -e "$(dev "$path")" ] || fail "nothing to overlay at $path"
	n=$(mounts | wc -l)
	copy=$H_WORK/overlay/$((n + 1))
	mkdir -p "$(dev "$H_WORK/overlay")"
	if [ "$2" = - ]; then
		mkdir "$(dev "$copy")"
	elif [ -n "$2" ]; then
		cp -a "$2" "$(dev "$copy")" || fail "cannot copy the test data $2"
	else
		cp -a "$(dev "$path")" "$(dev "$copy")" || fail "cannot copy $path"
	fi
	mount -o bind "$(dev "$copy")" "$(dev "$path")" || fail "cannot mount over $path"
	echo "$path" >> "$(dev "$H_WORK")/mounts"
}

protect() {
	[ $# -eq 1 ] || fail "protect: one path"
	declaring protect
	absolute "$1"
	log "protect $1"
	inputs="$inputs
$1"
	[ -n "$checking" ] && return
	overlay "$1"
}

use() {
	[ $# -eq 2 ] || fail "use: a path and the test data"
	declaring use
	absolute "$1"
	log "use $1 $2"
	[ "$2" = - ] || [ -e "$data/$2" ] || fail "no test data $2 in $data"
	inputs="$inputs
$1"
	[ -n "$checking" ] && return
	if [ "$2" = - ]; then
		overlay "$1" -
	else
		overlay "$1" "$data/$2"
	fi
}

record() {
	[ $# -ge 1 ] && [ $# -le 2 ] || fail "record: a path and maybe a name pattern"
	declaring record
	absolute "$1"
	log "record $1 ${2:-}"
	records="$records
$1|${2:-*}"
}

absolute() {
	case $1 in
		/*) ;;
		*) fail "not an absolute path: $1" ;;
	esac
}

# theme_dir: the theme MainUI's settings name, as settings_load reads it.
theme_dir() {
	sed -n 's/.*"theme"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$(dev $SDCARD/system.json)" 2> /dev/null | head -n 1
}

screen_inputs() {
	declaring screen_inputs
	log "screen_inputs"
	protect $SDCARD/system.json
	protect $SYSDIR/config
	[ ! -d "$(dev $SDCARD/Saves/CurrentProfile/theme)" ] || protect $SDCARD/Saves/CurrentProfile/theme
	records="$records
@theme|*
$SDCARD/miyoo/app/lang|*
/customer/app/lang|*
/customer/app|*.ttf
$SDCARD/miyoo/app/skin|*
$SYSDIR/res|*"
}

# manifest <path> <pattern> [list] [<source>]: one line "<md5> <size>
# <path>" per file, and its blob when the development machine does not have
# it yet; or "listed <size> <path>" alone. The files are read from <source>
# when it is given: the copy mounted over <path>, which is what the program
# reads there.
manifest() {
	local found file sum size label
	found=$(dev "${4:-$1}")
	[ -e "$found" ] || {
		echo "absent - $1" >> "$out/input/manifest.txt"
		return
	}
	find "$found" -type f -name "$2" 2> /dev/null | sort | while IFS= read -r file; do
		size=$(wc -c < "$file" | tr -d ' ')
		label=$1${file#"$found"}
		if [ "${3:-}" = list ]; then
			echo "listed $size $label" >> "$out/input/manifest.txt"
			continue
		fi
		sum=$(md5sum < "$file" | cut -d' ' -f1)
		echo "$sum $size $label" >> "$out/input/manifest.txt"
		if ! grep -qx "$sum" "$(dev "$known")" 2> /dev/null && [ ! -e "$out/blobs/$sum" ]; then
			mkdir -p "$out/blobs"
			cp "$file" "$out/blobs/$sum"
		fi
	done
}

# acting: the program is about to act, or be watched: the inputs are
# recorded now, once, and no step may declare another.
acting() {
	[ -z "$acted" ] || return 0
	acted=1
	[ -n "$checking" ] || inputs_recorded
}

declaring() {
	[ -z "$acted" ] || fail "$1 after the program started: the inputs are recorded"
}

# inputs_recorded: the input state, just before the program starts: the
# device, then every file the script protected, used or recorded.
inputs_recorded() {
	[ -z "$recorded" ] || return 0
	recorded=1
	{
		echo "onion $(cat "$(dev $SYSDIR/onionVersion/version.txt)" 2> /dev/null)"
		echo "model $(cat "$(dev /tmp/deviceModel)" 2> /dev/null)"
		echo "battery $(cat "$(dev /tmp/percBat)" 2> /dev/null)"
		echo "screen_resolution $(cat "$(dev /tmp/screen_resolution)" 2> /dev/null)"
		echo "time $(date +%Y-%m-%dT%H:%M:%S) TZ=${TZ:-}"
		echo "utc $(date -u +%Y-%m-%dT%H:%M:%S)"
		echo "kernel $(uname -r)"
	} > "$out/input/state.txt"
	local path pattern theme
	local n
	echo "$inputs" | while IFS= read -r path; do
		[ -n "$path" ] || continue
		n=$(mounts | grep -nxF "$path" | tail -n 1 | cut -d: -f1)
		manifest "$path" '*' copy "$H_WORK/overlay/$n"
	done
	theme=$(theme_dir)
	echo "$records" | while IFS='|' read -r path pattern how; do
		[ -n "$path" ] || continue
		if [ "$path" = @theme ]; then
			[ -n "$theme" ] || continue
			path=${theme%/}
		fi
		manifest "$path" "$pattern" "$how"
	done
	# A program the script does not start, such as a daemon of the system.
	[ -z "${name:-}" ] || ! running || record_binary
}

# list <path>: the files under <path> by size and name, without their
# content, for an input too large to copy whose names are what counts.
list() {
	[ $# -eq 1 ] || fail "list: one path"
	declaring list
	absolute "$1"
	log "list $1"
	records="$records
$1|*|list"
}

# shell <command>: a command run on the device, to set up what a program
# polls for (a file it waits for, a message it shows). It writes only in
# the harness's work folder, /tmp, or a path under an overlay.
shell() {
	[ $# -eq 1 ] || fail "shell: one command"
	log "shell $1"
	[ -n "$checking" ] && return
	(cd "$(dev "$H_WORK")" && PATH=$RUNTIME_PATH LD_LIBRARY_PATH=$RUNTIME_LIBS sh -c "$1") ||
		fail "shell: $1 failed"
}

keep() {
	[ $# -eq 1 ] || fail "keep: one path"
	absolute "$1"
	log "keep $1"
	kept="$kept
$1"
}

keep_files() {
	local path
	echo "$kept" | while IFS= read -r path; do
		[ -n "$path" ] || continue
		if [ -e "$(dev "$path")" ]; then
			mkdir -p "$out/files$(dirname "$path")"
			cp -a "$(dev "$path")" "$out/files$path"
		else
			log "kept $path: absent"
		fi
	done
}

requires() {
	case $1 in
		charging)
			log "requires charging"
			[ -n "$checking" ] && return
			# runtime.sh's test for the Miyoo Mini Plus: bit 2 of axp's status.
			local status
			status=$(axp 0 2> /dev/null | cut -d':' -f2)
			[ -n "$status" ] && [ $((0x$status & 4)) -eq 4 ] || skip "the device is not charging"
			;;
		file)
			absolute "$2"
			log "requires file $2"
			[ -n "$checking" ] || [ -e "$(dev "$2")" ] || skip "no $2"
			;;
		no-file)
			absolute "$2"
			log "requires no file $2"
			[ -n "$checking" ] && return
			# A pattern, expanded here: split on purpose.
			local match
			# shellcheck disable=SC2086
			for match in $(dev "$2"); do
				[ ! -e "$match" ] || skip "there is ${match#"$H_ROOT"}"
			done
			;;
		model)
			log "requires model $2"
			[ -n "$checking" ] || [ "$(cat "$(dev /tmp/deviceModel)" 2> /dev/null)" = "$2" ] || skip "the device is not model $2"
			;;
		setting)
			[ $# -eq 3 ] || fail "requires setting: a key of system.json and its value"
			log "requires setting $2 $3"
			[ -n "$checking" ] && return
			grep -q "\"$2\"[[:space:]]*:[[:space:]]*$3\b" "$(dev $SDCARD/system.json)" ||
				skip "$2 is not $3 in system.json"
			;;
		*) fail "requires: charging, file <path>, no-file <pattern>, model <id> or setting <key> <value>" ;;
	esac
}

skip() {
	log "skipped: $1"
	echo "skipped: $1" > "$out/skipped"
	exit 0
}

note() {
	log "note $*"
}

############################################################
# Cleaning up

unmount_all() {
	local path
	mounts | sed -n '1!G;h;$p' | while IFS= read -r path; do
		umount "$(dev "$path")" 2> /dev/null || umount -l "$(dev "$path")" ||
			echo "harness: cannot unmount $path" >&2
	done
	rm -rf "$(dev "$H_WORK")/mounts" "$(dev "$H_WORK/overlay")"
}

# Whatever happens, the program ends, the overlays go, MainUI comes back.
cleanup() {
	local status=$?
	trap - EXIT HUP INT TERM
	[ -z "$checking" ] || exit "$status"
	if [ -n "${name:-}" ] && [ -n "$launched$daemon_command" ]; then
		running && { log "still running: SIGTERM"; terminate; }
	fi
	keep_files
	unmount_all
	if [ -n "$daemon_command" ]; then
		start_daemon
		log "restarted $name outside the overlays"
	fi
	if [ -n "$launched" ]; then
		touch "$(dev "$HOLD_DIR")/released"
		wait_until "$H_MAINUI_TIMEOUT" mainui_running || log "MainUI did not come back"
		# MainUI draws its first frame a moment after it starts.
		nap 3
	fi
	log "end"
	exit "$status"
}

############################################################

preflight() {
	unmount_all
	[ ! -e "$(dev "$HOLD_DIR")" ] || touch "$(dev "$HOLD_DIR")/released"
	echo "onion $(cat "$(dev $SYSDIR/onionVersion/version.txt)" 2> /dev/null)"
	echo "model $(cat "$(dev /tmp/deviceModel)" 2> /dev/null)"
	echo "battery $(cat "$(dev /tmp/percBat)" 2> /dev/null)"
	mainui_running && echo "MainUI running" || echo "MainUI NOT running"
	echo "free memory $(sed -n 's/^MemAvailable: *//p' "$H_ROOT/proc/meminfo" 2> /dev/null)"
}

case_script() {
	script=$1
	[ -f "$script" ] || fail "no capture script $script"
	data=$(cd "$(dirname "$script")/.." && pwd)/data
	name=
	inputs=
	records=
	kept=
	grabbed=
	launched=
	recorded=
	acted=
	daemon_command=
	known=$H_WORK/known
}

checking=
case "${1:-}" in
	preflight)
		preflight
		;;
	check)
		[ $# -eq 2 ] || fail "usage: harness.sh check <capture script>"
		checking=1
		case_script "$2"
		# shellcheck disable=SC1090
		. "$script"
		;;
	run)
		[ $# -eq 3 ] || fail "usage: harness.sh run <capture script> <out dir>"
		case_script "$2"
		out=$3
		rm -rf "$out"
		mkdir -p "$out/input" "$(dev "$H_WORK")"
		: > "$out/input/state.txt"
		: > "$out/input/manifest.txt"
		start=$(cut -d' ' -f1 "$H_UPTIME" | tr -d .)
		trap cleanup EXIT
		trap 'exit 129' HUP
		trap 'exit 130' INT
		trap 'exit 143' TERM
		log "script $(basename "$script" .sh)"
		# shellcheck disable=SC1090
		. "$script"
		inputs_recorded
		;;
	*)
		fail "usage: harness.sh preflight | check <capture script> | run <capture script> <out dir>"
		;;
esac
