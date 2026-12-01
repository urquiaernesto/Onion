# What the cases put around `detectKey`, sourced by them: the input device it
# asks for the state of the keys. It is faked from outside the program, the
# same way for the C and for the Port.
#
# The device is the real path, /dev/input/event0, which only exists inside
# the toolchain image because a case makes it. It is removed when the case
# ends.
#
# What a case can put there is a file, and a file refuses the question the
# program asks (the `EVIOCGKEY` ioctl), which only the kernel's own input
# devices answer. So the cases reach everything up to a key that is held, and
# never that: see the inventory.

device=/dev/input/event0

# Never a machine's real input device.
[ ! -c "$device" ] || {
	echo "$device is a real device: the cases only run in the toolchain image" >&2
	exit 99
}
rm -rf "$device"
mkdir -p "$(dirname "$device")"
trap 'rm -rf "$device"' EXIT

# pressed <argument>...: runs `detectKey` with the arguments and prints them,
# in brackets, with what a script reads from its status.
pressed() {
	local status=0
	detectKey "$@" || status=$?
	printf '[%s] ' "$@"
	echo "status $status"
}
