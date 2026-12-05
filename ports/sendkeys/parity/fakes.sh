# What the cases put around `sendkeys`, sourced by them: the input device it
# writes to, faked from outside the program, the same way for the C and for
# the Port.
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
rm -rf "$device"
mkdir -p "$(dirname "$device")"
trap 'rm -rf "$device"' EXIT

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

# The names the cases use for what they send and find.
EV_SYN=0 EV_KEY=1
MENU=1 A=57 SELECT=97 START=28
RELEASED=0 PRESSED=1 REPEATED=2

# sent: prints what the device holds, one line per 16 bytes: the type, the
# code and the value of the event they are. The time is left out: the C
# writes whatever its stack held there, and the kernel does not read it.
sent() {
	local -a byte
	if [ ! -e "$device" ]; then
		echo "there is no device"
		return
	fi
	[ -s "$device" ] || echo "the device is empty"
	od -An -v -tu1 -w16 "$device" | while read -r -a byte; do
		if [ ${#byte[@]} -lt 16 ]; then
			echo "${#byte[@]} bytes that are no event"
			continue
		fi
		local value=$((byte[12] | byte[13] << 8 | byte[14] << 16 | byte[15] << 24))
		[ "$value" -lt 2147483648 ] || value=$((value - 4294967296))
		echo "type $((byte[8] | byte[9] << 8)) code $((byte[10] | byte[11] << 8)) value $value"
	done
}
