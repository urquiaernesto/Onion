# What the cases put around `pressMenu2Kill`, sourced by them: the input
# device it reads and the `pkill` it runs. Both are faked from outside the
# program, the same way for the C and for the Port.
#
# The device is the real path, /dev/input/event0, which only exists inside
# the toolchain image because a case makes it. It is removed when the case
# ends.

device=/dev/input/event0

# Never a machine's real input device.
[ ! -c "$device" ] || {
	echo "$device is a real device: the cases only run in the toolchain image" >&2
	exit 99
}
rm -f "$device"
mkdir -p "$(dirname "$device")"
trap 'rm -f "$device"' EXIT

# event <type> <code> <value>: prints one `struct input_event` as the device
# has it, 16 bytes: a time of two 32-bit numbers, left at zero, then the
# type and the code in 16 bits each and the value in 32, low byte first.
event() {
	local format
	format=$(printf '\\x%02x' 0 0 0 0 0 0 0 0 \
		$(($1 & 255)) $(($1 >> 8 & 255)) $(($2 & 255)) $(($2 >> 8 & 255)) \
		$(($3 & 255)) $(($3 >> 8 & 255)) $(($3 >> 16 & 255)) $(($3 >> 24 & 255)))
	# shellcheck disable=SC2059
	printf "$format"
}

# The names the cases use for what they send.
EV_SYN=0 EV_KEY=1 EV_REL=2
MENU=1 A=57 POWER=116
RELEASED=0 PRESSED=1 REPEATED=2

# fake_pkill [<status>]: puts a `pkill` first on PATH that writes how it was
# called to the file `killed`, one argument per pair of brackets, and ends
# with the status given.
fake_pkill() {
	mkdir -p "$PWD/fakes"
	cat > "$PWD/fakes/pkill" <<- FAKE
		#!/bin/bash
		{
			printf 'pkill'
			[ \$# -eq 0 ] || printf ' [%s]' "\$@"
			echo
		} >> "$PWD/killed"
		exit ${1:-0}
	FAKE
	chmod +x "$PWD/fakes/pkill"
	PATH=$PWD/fakes:$PATH
}

# killed: prints every call to the fake `pkill` so far.
killed() {
	if [ -e killed ]; then
		cat killed
	else
		echo "pkill was not called"
	fi
}
