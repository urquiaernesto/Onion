# The device as `read_uuid` sees it, sourced by every case. The program runs
# /config/riu_r, the device's tool that reads a register of the chip, through
# a shell. Here /config/riu_r is a script of the case's own that prints what
# the case gave it for the register asked for, and nothing for any other. It
# keeps every call it gets in riu-calls. /config is removed when the case
# ends.

rm -rf /config
mkdir -p /config riu
cat > /config/riu_r <<RIU
#!/bin/sh
echo "\$*" >> "$PWD/riu-calls"
[ ! -f "$PWD/riu/\$1-\$2" ] || cat "$PWD/riu/\$1-\$2"
RIU
chmod +x /config/riu_r
trap 'rm -rf /config' EXIT

# riu <register> <format> [<argument>...]: what riu_r prints for that
# register of bank 20, written by printf, so a case can give it any bytes.
riu() {
	local register=$1
	shift
	# shellcheck disable=SC2059
	printf "$@" > "riu/20-$register"
}

# register <register> <value>: riu_r as it prints a register: a line that
# names it, then its value.
register() {
	riu "$1" 'BANK:0x0020 OFFSET:0x%s\n%s\n' "$1" "$2"
}

# serial <18> <17> <16>: the values of the three registers the serial number
# is read from. What the C keeps of them, newlines included, has to fit in 21
# bytes: past that it overflows its buffer (see intended-differences.md).
serial() {
	register 18 "$1"
	register 17 "$2"
	register 16 "$3"
}

# run <argument>...: runs the program and shows how it ended.
run() {
	local status=0
	read_uuid "$@" || status=$?
	echo "status $status"
}
