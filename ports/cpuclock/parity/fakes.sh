# What the cases put around `cpuclock`, sourced by them: the model in
# /tmp/deviceModel, the PLL's registers in /dev/mem and the two cpufreq
# files in /sys. All are faked from outside the program, the same way for
# the C and for the Port, and removed when the case ends.
#
# /dev/mem is a sparse file as large as the address of the PLL's registers
# plus their page: the program maps that page of it as it maps the
# hardware's. Nothing changes a register behind the program's back but the
# case, so the PLL is "done" when the case says so.
#
# /sys is read-only in the toolchain image. qemu, run with the sysroot as
# `-L` (tools/run-arm.sh), opens a path under that sysroot first when it
# exists there, so the cpufreq files are made there (its `sys` is an empty
# folder) and the program finds
# them at their real paths.

mem=/dev/mem
sysroot=/opt/miyoomini-toolchain/arm-linux-gnueabihf/libc
policy=$sysroot/sys/devices/system/cpu/cpufreq/policy0
model_file=/tmp/deviceModel

# Never a machine's real memory or a device's files.
[ ! -c "$mem" ] && [ -d "$sysroot" ] && [ ! -e "$sysroot/sys/devices" ] && [ ! -e "$model_file" ] || {
	echo "not the toolchain image, or a case left its fakes: the cases only run there" >&2
	exit 99
}
trap 'rm -rf "$mem" "$sysroot/sys/devices" "$model_file"' EXIT

# BASE_REG_MPLL_PA, and PLL_SIZE bytes from it.
pll=$((0x1F000000 + 0x103000 * 2))
pll_size=$((0x1000))

# model <text>: what /tmp/deviceModel holds, as runtime.sh writes it
# (`echo -n`).
model() {
	printf '%s' "$1" > "$model_file"
}

# pll: makes /dev/mem with every register at zero.
pll() {
	truncate -s $((pll + pll_size)) "$mem"
}

# register <index> <value>: sets the 16-bit register `p16[index]`, low byte
# first.
register() {
	local format
	format=$(printf '\\x%02x\\x%02x' $(($2 & 255)) $(($2 >> 8 & 255)))
	# shellcheck disable=SC2059
	printf "$format" | dd of="$mem" bs=1 seek=$((pll + $1 * 2)) conv=notrunc status=none
}

# registers: prints every register of the page that is not zero, as
# `index=value` in hexadecimal.
registers() {
	dd if="$mem" bs=4096 skip=$((pll / 4096)) count=1 status=none |
		od -An -v -tx2 -w2 | awk '$1 != "0000" { printf "%03x=%s\n", NR - 1, $1 }'
}

# clock_at <MHz>: the PLL as the kernel leaves it at that clock, with a post
# divider of 2 and the "done" bit set: the LPF the C would set for it.
clock_at() {
	local lpf=$((432000000 * 524288 / ($1 * 1000000 / 16)))
	pll
	register 0x232 1
	register 0x2A4 $((lpf & 0xFFFF))
	register 0x2A6 $((lpf >> 16))
	register 0x2BA 1
}

# cpufreq [<governor> <setspeed>]: makes the two files with what they hold
# before the program runs.
cpufreq() {
	mkdir -p "$policy"
	printf '%s' "${1:-performance}" > "$policy/scaling_governor"
	printf '%s' "${2:-<unsupported>}" > "$policy/scaling_setspeed"
}

# cpufreq_files: prints what the two files hold, each on a line of its own.
cpufreq_files() {
	local file
	for file in scaling_governor scaling_setspeed; do
		if [ -e "$policy/$file" ]; then
			echo "$file: $(cat "$policy/$file")"
		else
			echo "$file: none"
		fi
	done
}

# after <command>...: runs it and prints its status, so the case goes on to
# show what it left.
after() {
	local status=0
	"$@" || status=$?
	echo "status $status"
}
