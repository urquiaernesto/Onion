# What the cases put around `axp`, sourced by them: the I2C bus it talks to
# the power chip through, faked from outside the program, the same way for
# the C and for the Port.
#
# The bus is the real path, /dev/i2c-1, which only exists inside the
# toolchain image when a case makes it. No case can make it an I2C bus:
# whatever the case puts there, the program's transfers to the chip fail, as
# they do on a device whose chip does not answer. It is removed when the
# case ends.

bus=/dev/i2c-1

# Never a machine's real bus: a write to the power chip can break it.
[ ! -c "$bus" ] || {
	echo "$bus is a real device: the cases only run in the toolchain image" >&2
	exit 99
}
rm -rf "$bus"
trap 'rm -rf "$bus"' EXIT

# no_bus, bus_a_file, bus_a_directory: what is at the bus's path. A file
# opens and refuses every transfer; a directory does not open.
no_bus() {
	rm -rf "$bus"
}
bus_a_file() {
	rm -rf "$bus"
	printf 'what the file held\n' > "$bus"
}
bus_a_directory() {
	rm -rf "$bus"
	mkdir "$bus"
}

# bus_after: prints what is at the bus's path, to show the program left it
# as it was.
bus_after() {
	if [ -d "$bus" ]; then
		echo "the bus is a directory holding: $(ls -A "$bus")"
	elif [ -f "$bus" ]; then
		echo "the bus is a file holding: $(cat "$bus")"
	elif [ -e "$bus" ]; then
		echo "the bus is something else"
	else
		echo "there is no bus"
	fi
}

# axp_run <argument>...: runs the program, prints its stdout and then its
# status. The usage names the program as it was run, which under qemu is the
# path of the binary, different for the C and the Port: the folder is left
# out.
axp_run() {
	local status=0
	axp "$@" > out || status=$?
	sed 's|^Usage: .*/axp |Usage: <folder>/axp |' out
	echo "[status $status]"
	rm -f out
}
