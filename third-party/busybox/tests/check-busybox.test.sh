#!/bin/bash
# The check every BusyBox built for the device must pass (check-busybox.sh):
# CPU attributes, glibc version, dynamic linking, applets and the logged
# compile and link lines. The last tests fail every call of every tool the
# check runs, in turn: none may leave a pass.
#
#   bash third-party/busybox/tests/check-busybox.test.sh
#
# Needs bash and the usual Unix tools only: the cross binutils and qemu are
# fakes.

. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/busybox.sh"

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

a_busybox_with_vfpv4_d16_is_refused() {
	# 16 double registers, not NEON's 32: the Cortex-A7 has 32.
	ATTRIBUTES=${ATTRIBUTES/VFPv4/VFPv4-D16}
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

# BusyBox's size tuning, from its Makefile.flags.
TUNING='-finline-limit=0 -fno-guess-branch-probability -falign-functions=1 -falign-jumps=1 -falign-labels=1 -falign-loops=1'

a_line_at_o2_with_the_size_tuning_is_refused() {
	LINES="$LINES
arm-linux-gnueabihf-gcc-8 -Os $TUNING -c -o b.o b.c $CPU -O2"
	variant
	assert_contains "$(refused)" 'FAIL - compile lines: 1 of 4 at -O2 or -O3 carry the size tuning'
}

a_line_at_o3_with_one_flag_of_the_size_tuning_is_refused() {
	LINES="$LINES
arm-linux-gnueabihf-gcc-8 -Os -falign-loops=1 -c -o b.o b.c $CPU -O3 -flto"
	variant
	assert_contains "$(refused)" 'FAIL - compile lines: 1 of 4 at -O2 or -O3 carry the size tuning'
}

the_size_tuning_at_os_is_kept() {
	LINES="arm-linux-gnueabihf-gcc-8 -Os $TUNING -c -o a.o a.c $CPU -Os
arm-linux-gnueabihf-gcc-8 -o busybox_unstripped a.o $CPU -Os -flto"
	variant
	out=$(check) || fail "refused: $out"
	assert_contains "$out" 'ok - compile lines: none at -O2 or -O3 carries the size tuning'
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

shimmed() {
	rm -f counts/*
	PATH="$sandbox/shims:$sandbox/bin:/usr/bin:/bin" "$RECIPE/check-busybox.sh" v
}

a_tool_that_fails_never_leaves_a_pass() {
	local tool n calls out status faults=0
	variant
	# shellcheck disable=SC2086 # one word per tool
	shims $TOOLS
	out=$(FAULT_AT='' shimmed) || fail "refused without a fault: $out"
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
it "refuses a BusyBox with VFPv4-D16" a_busybox_with_vfpv4_d16_is_refused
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
it "refuses a line at -O2 with the size tuning" a_line_at_o2_with_the_size_tuning_is_refused
it "refuses a line at -O3 with one flag of the size tuning" a_line_at_o3_with_one_flag_of_the_size_tuning_is_refused
it "keeps the size tuning at -Os" the_size_tuning_at_os_is_kept
it "refuses an empty log" an_empty_log_is_refused
it "gives no pass without a log" a_missing_log_gives_no_pass
it "gives no pass on an unreadable binary" an_unreadable_binary_gives_no_pass
it "never passes when a tool it runs fails" a_tool_that_fails_never_leaves_a_pass

finish
