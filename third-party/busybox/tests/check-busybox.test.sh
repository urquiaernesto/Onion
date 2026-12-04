#!/bin/bash
# The check every BusyBox built for the device must pass (check-busybox.sh):
# CPU attributes, glibc version, dynamic linking, applets and the logged
# compile and link lines. The last tests fail every call of every tool the
# check runs, in turn: none may leave a pass.
#
#   bash third-party/busybox/tests/check-busybox.test.sh
#
# Needs bash and the usual Unix tools only: the cross binutils and qemu are
# fakes. The harness is a small copy of .github/scripts/tests/lib.sh, which
# lives only on integration branches that have not reached main yet; when one
# of them lands, this file moves there as busybox.test.sh and sources it.

set -u

RECIPE=$(cd "$(dirname "$0")/.." && pwd)
SCRATCH=$(mktemp -d)
trap 'rm -rf "$SCRATCH"' EXIT

passed=0
failed=0

# it "<what the code does>" <function>: runs the function in a subshell with
# its own empty sandbox as working directory.
it() {
	local name=$1 fn=$2 out
	sandbox=$SCRATCH/$((passed + failed))
	mkdir -p "$sandbox/bin"
	if out=$(cd "$sandbox" && "$fn" 2>&1); then
		passed=$((passed + 1))
		echo "ok - $name"
	else
		failed=$((failed + 1))
		echo "not ok - $name"
		echo "$out" | sed 's/^/    /'
	fi
}

fail() {
	echo "$1"
	exit 1
}

assert_contains() {
	case "$1" in
		*"$2"*) ;;
		*) fail "expected to find: $2
in: $1" ;;
	esac
}

assert_not_contains() {
	case "$1" in
		*"$2"*) fail "expected not to find: $2
in: $1" ;;
	esac
}

# fake <name>: the script read from stdin, as a command that shadows the real
# one for the check.
fake() {
	cat > "$sandbox/bin/$1"
	chmod +x "$sandbox/bin/$1"
}

# A BusyBox as the cross binutils and qemu describe it, built right. Each part
# can be replaced before the fakes are written: ATTRIBUTES (readelf -A),
# NEEDED (readelf -d), VERSIONS (objdump -T), APPLETS (busybox --list under
# qemu), LINES (compile-lines.txt).
ATTRIBUTES='Attribute Section: aeabi
File Attributes
  Tag_CPU_name: "7-A"
  Tag_CPU_arch: v7
  Tag_CPU_arch_profile: Application
  Tag_FP_arch: VFPv4
  Tag_Advanced_SIMD_arch: NEONv1 with Fused-MAC
  Tag_ABI_VFP_args: VFP registers
  Tag_DIV_use: Allowed in v7-A with integer division extension
  Tag_Virtualization_use: TrustZone and Virtualization Extensions'
NEEDED=' 0x00000001 (NEEDED)                     Shared library: [libm.so.6]
 0x00000001 (NEEDED)                     Shared library: [libresolv.so.2]
 0x00000001 (NEEDED)                     Shared library: [libc.so.6]'
VERSIONS='00000000      DF *UND*	00000000  GLIBC_2.4   memcpy
00000000      DF *UND*	00000000  GLIBC_2.28  fcntl64'
# Every applet of the Stock firmware's 1.20.2 but catv, which 1.38.0 dropped.
APPLETS=$(grep -v '^#' "$RECIPE/applets-1.20.2.txt" | grep -vx catv)
CPU='-marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard'
LINES="arm-linux-gnueabihf-gcc-8 -Os -c -o a.o a.c $CPU -O2
arm-linux-gnueabihf-gcc-8 -nostdlib -r -o built-in.o a.o $CPU -O2
arm-linux-gnueabihf-gcc-8 -o busybox_unstripped -Wl,--start-group built-in.o -Wl,--end-group $CPU -O2"

# A fake of a tool that reads the binary starts by reading it, the last of
# its arguments, as the real one does.
READS_THE_BINARY='for binary; do :; done
[ -r "$binary" ] || { echo "${0##*/}: $binary: Permission denied" >&2; exit 1; }'

# variant: the variant folder v/ as build-busybox.sh leaves it, and the tools
# that read its binary.
variant() {
	mkdir -p v
	echo 'not really ARM' > v/busybox
	printf '%s\n' "$LINES" > v/compile-lines.txt
	fake arm-linux-gnueabihf-readelf <<FAKE
#!/bin/bash
$READS_THE_BINARY
case \$1 in
	-A) printf '%s\n' "$ATTRIBUTES" ;;
	-d) printf '%s\n' "$NEEDED" ;;
esac
FAKE
	fake arm-linux-gnueabihf-objdump <<FAKE
#!/bin/bash
$READS_THE_BINARY
printf '%s\n' "$VERSIONS"
FAKE
	# qemu-arm-static -L <root> <busybox> --list
	fake qemu-arm-static <<FAKE
#!/bin/bash
[ "\$1 \$2 \$4" = '-L /usr/arm-linux-gnueabihf --list' ] || exit 1
[ -r "\$3" ] || { echo "qemu: \$3: Permission denied" >&2; exit 1; }
printf '%s\n' "$APPLETS"
FAKE
}

check() {
	PATH="$sandbox/bin:/usr/bin:/bin" "$RECIPE/check-busybox.sh" v
}

# refused: the check's output, which must end in a failure.
refused() {
	local out status=0
	out=$(check) || status=$?
	[ "$status" -ne 0 ] || fail "the check passed: $out"
	echo "$out"
}

a_busybox_built_for_the_cortex_a7_passes() {
	variant
	out=$(check) || fail "refused: $out"
	assert_not_contains "$out" FAIL
	assert_contains "$out" 'end - every check ran'
}

a_busybox_without_neon_is_refused() {
	ATTRIBUTES=${ATTRIBUTES/NEONv1 with Fused-MAC/Not Allowed}
	variant
	assert_contains "$(refused)" 'FAIL - CPU'
}

a_busybox_with_vfpv3_is_refused() {
	ATTRIBUTES=${ATTRIBUTES/VFPv4/VFPv3}
	variant
	assert_contains "$(refused)" 'FAIL - CPU'
}

a_busybox_for_plain_armv7_without_divide_or_virtualization_is_refused() {
	ATTRIBUTES=$(grep -v 'Tag_DIV_use\|Tag_Virtualization_use' <<< "$ATTRIBUTES")
	variant
	assert_contains "$(refused)" 'FAIL - CPU'
}

a_soft_float_busybox_is_refused() {
	ATTRIBUTES=$(grep -v 'Tag_ABI_VFP_args' <<< "$ATTRIBUTES")
	variant
	assert_contains "$(refused)" 'FAIL - CPU'
}

a_busybox_needing_glibc_2_29_is_refused() {
	VERSIONS="$VERSIONS
00000000      DF *UND*	00000000  GLIBC_2.29  exp"
	variant
	assert_contains "$(refused)" 'FAIL - glibc: needs 2.29'
}

glibc_2_3_4_is_older_than_2_28() {
	VERSIONS="$VERSIONS
00000000      DF *UND*	00000000  GLIBC_2.3.4  y"
	variant
	out=$(check) || fail "refused: $out"
	assert_contains "$out" 'ok - glibc: needs 2.28'
}

a_static_busybox_is_refused() {
	NEEDED='There is no dynamic section in this file.'
	VERSIONS=''
	variant
	out=$(refused)
	assert_contains "$out" 'FAIL - linked dynamically'
	assert_contains "$out" 'FAIL - glibc'
}

a_busybox_without_tcpsvd_is_refused() {
	APPLETS=$(grep -vx tcpsvd <<< "$APPLETS")
	variant
	assert_contains "$(refused)" 'FAIL - applets: 1 missing: tcpsvd'
}

a_busybox_without_ftpd_or_telnetd_is_refused() {
	APPLETS=$(grep -vx 'ftpd\|telnetd' <<< "$APPLETS")
	variant
	assert_contains "$(refused)" 'FAIL - applets: 2 missing: ftpd telnetd'
}

a_busybox_without_an_applet_of_1_20_2_is_refused() {
	APPLETS=$(grep -vx 'sed' <<< "$APPLETS")
	variant
	assert_contains "$(refused)" 'FAIL - applets: 1 missing: sed'
}

a_busybox_that_lists_no_applets_is_refused() {
	APPLETS=''
	variant
	assert_contains "$(refused)" 'FAIL - applets: 351 missing'
}

applets_1_38_0_added_are_welcome() {
	APPLETS="$APPLETS
tree
seedrng"
	variant
	out=$(check) || fail "refused: $out"
	assert_contains "$out" 'ok - applets: all 351'
}

a_compile_line_without_neon_is_refused() {
	LINES="$LINES
arm-linux-gnueabihf-gcc-8 -c -o b.o b.c -marm -march=armv7ve -mtune=cortex-a7 -mfloat-abi=hard -O2"
	variant
	assert_contains "$(refused)" 'FAIL - compile lines: 1 of 4 lack the CPU flags'
}

a_cpu_flag_overridden_later_on_the_line_is_refused() {
	LINES="$LINES
arm-linux-gnueabihf-gcc-8 -c -o b.o b.c $CPU -mthumb -O2
arm-linux-gnueabihf-gcc-8 -c -o c.o c.c $CPU -mfpu=vfpv3 -O2"
	variant
	assert_contains "$(refused)" 'FAIL - compile lines: 2 of 5 lack the CPU flags'
}

a_cpu_flag_spelled_differently_is_refused() {
	LINES="$LINES
arm-linux-gnueabihf-gcc-8 -c -o b.o b.c ${CPU/armv7ve/armv7ve+simd} -O2"
	variant
	assert_contains "$(refused)" 'FAIL - compile lines: 1 of 4 lack the CPU flags'
}

a_line_built_with_ofast_is_refused() {
	LINES="$LINES
arm-linux-gnueabihf-gcc-8 -c -o b.o b.c $CPU -Ofast"
	variant
	assert_contains "$(refused)" 'FAIL - compile lines: 1 of 4 use -Ofast'
}

an_empty_log_is_refused() {
	LINES=''
	variant
	: > v/compile-lines.txt
	assert_contains "$(refused)" 'FAIL - compile lines: none logged'
}

a_missing_log_gives_no_pass() {
	variant
	rm v/compile-lines.txt
	out=$(refused)
	assert_not_contains "$out" 'end - every check ran'
}

an_unreadable_binary_gives_no_pass() {
	variant
	chmod 000 v/busybox
	out=$(refused)
	assert_not_contains "$out" 'end - every check ran'
}

# Fault injection: each tool the check runs is shimmed so that one call of it
# fails, with status 2 and nothing printed, the way a tool that cannot read
# its input does. The check is run once per call it makes without a fault:
# every faulted run must exit non-zero and never print its last line.
TOOLS='arm-linux-gnueabihf-readelf arm-linux-gnueabihf-objdump qemu-arm-static awk grep dirname'

# shims: a shim per tool in shims/, ahead of bin/ on PATH, that counts its
# calls in counts/<tool> and fails the one FAULT_AT names, as <tool>:<n>.
shims() {
	local tool real
	mkdir -p shims counts
	for tool in $TOOLS; do
		real=$sandbox/bin/$tool
		[ -x "$real" ] || real=$(command -v "$tool")
		cat > "shims/$tool" << SHIM
#!/bin/bash
n=\$((\$(cat "$sandbox/counts/$tool" 2> /dev/null || echo 0) + 1))
echo "\$n" > "$sandbox/counts/$tool"
[ "\${FAULT_AT:-}" != "$tool:\$n" ] || exit 2
exec "$real" "\$@"
SHIM
		chmod +x "shims/$tool"
	done
}

shimmed() {
	rm -f counts/*
	PATH="$sandbox/shims:$sandbox/bin:/usr/bin:/bin" "$RECIPE/check-busybox.sh" v
}

a_tool_that_fails_never_leaves_a_pass() {
	local tool n calls out status faults=0
	variant
	shims
	out=$(FAULT_AT= shimmed) || fail "refused without a fault: $out"
	for tool in $TOOLS; do
		calls=$(cat "counts/$tool" 2> /dev/null || echo 0)
		[ "$calls" -gt 0 ] || fail "the check never calls $tool: no fault is injected"
		eval "count_$(echo "$tool" | tr -c 'a-z0-9\n' _)=$calls"
	done
	for tool in $TOOLS; do
		eval "calls=\$count_$(echo "$tool" | tr -c 'a-z0-9\n' _)"
		for ((n = 1; n <= calls; n++)); do
			status=0
			out=$(FAULT_AT=$tool:$n shimmed 2>&1) || status=$?
			[ "$status" -ne 0 ] || fail "exit 0 with call $n of $tool failed: $out"
			assert_not_contains "$out" 'end - every check ran'
			faults=$((faults + 1))
		done
	done
	echo "$faults faults injected"
}

it "passes a BusyBox built for the Cortex-A7" a_busybox_built_for_the_cortex_a7_passes
it "refuses a BusyBox without NEON" a_busybox_without_neon_is_refused
it "refuses a BusyBox with VFPv3" a_busybox_with_vfpv3_is_refused
it "refuses plain ARMv7, without divide or Virtualization" a_busybox_for_plain_armv7_without_divide_or_virtualization_is_refused
it "refuses a soft-float BusyBox" a_soft_float_busybox_is_refused
it "refuses a BusyBox that needs glibc 2.29" a_busybox_needing_glibc_2_29_is_refused
it "reads glibc 2.3.4 as older than 2.28" glibc_2_3_4_is_older_than_2_28
it "refuses a static BusyBox" a_static_busybox_is_refused
it "refuses a BusyBox without tcpsvd" a_busybox_without_tcpsvd_is_refused
it "refuses a BusyBox without ftpd or telnetd" a_busybox_without_ftpd_or_telnetd_is_refused
it "refuses a BusyBox without an applet of 1.20.2" a_busybox_without_an_applet_of_1_20_2_is_refused
it "refuses a BusyBox that lists no applets" a_busybox_that_lists_no_applets_is_refused
it "accepts applets 1.38.0 added" applets_1_38_0_added_are_welcome
it "refuses a compile line without NEON" a_compile_line_without_neon_is_refused
it "refuses a CPU flag overridden later on the line" a_cpu_flag_overridden_later_on_the_line_is_refused
it "refuses a CPU flag spelled differently" a_cpu_flag_spelled_differently_is_refused
it "refuses a line built with -Ofast" a_line_built_with_ofast_is_refused
it "refuses an empty log" an_empty_log_is_refused
it "gives no pass without a log" a_missing_log_gives_no_pass
it "gives no pass on an unreadable binary" an_unreadable_binary_gives_no_pass
it "never passes when a tool it runs fails" a_tool_that_fails_never_leaves_a_pass

[ "$failed" -eq 0 ]
