#!/bin/bash
# The steps of build-busybox.sh that run without Docker: the applets of the
# Stock firmware's 1.20.2 that a BusyBox source no longer declares
# (--dropped), which the build compares with dropped.txt; the step that
# checks a variant and keeps its checks.txt (--check); and the verdict on a
# variant at the end of a run (--verdict). The last tests fail every call of
# every tool the two last steps run, in turn: none may leave a pass.
#
#   bash third-party/busybox/tests/build-busybox.test.sh

. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/busybox.sh"

dropped() {
	"$RECIPE/build-busybox.sh" --dropped src
}

# declare_all_but <applet>...: a source tree that declares every applet of
# 1.20.2 but the given ones, one per file, in the plain shape.
declare_all_but() {
	local applet skip
	mkdir -p src/all
	while IFS= read -r applet; do
		for skip in "$@"; do
			[ "$applet" != "$skip" ] || continue 2
		done
		echo "//applet:IF_X(APPLET($applet, BB_DIR_BIN, BB_SUID_DROP))"
	done < <(grep -v '^#' "$RECIPE/applets-1.20.2.txt") > src/all/applets.c
}

a_source_that_declares_every_applet_drops_none() {
	declare_all_but
	assert_eq '' "$(dropped)"
}

the_applets_a_source_lacks_are_listed_in_the_order_of_1_20_2() {
	declare_all_but sed catv
	assert_eq 'catv
sed' "$(dropped)"
}

declarations_padded_nested_or_renamed_are_read() {
	declare_all_but uname ip '[[' add-shell
	mkdir -p src/coreutils src/networking src/loginutils
	cat > src/coreutils/uname.c << 'EOF'
//applet:IF_UNAME(APPLET_NOFORK(  uname, uname, BB_DIR_BIN, BB_SUID_DROP, uname))
EOF
	cat > src/networking/ip.h << 'EOF'
//applet:IF_IP(      APPLET_NOEXEC(ip      , ip      , BB_DIR_SBIN, BB_SUID_DROP, ip      ))
EOF
	cat > src/loginutils/add-remove-shell.c << 'EOF'
//applet:IF_ADD_SHELL(   IF_FEATURE_X(APPLET_ODDNAME(add-shell   , add_remove_shell, BB_DIR_USR_SBIN, BB_SUID_DROP, add_shell   )))
//applet:IF_TEST2(APPLET_ODDNAME([[, test, BB_DIR_USR_BIN, BB_SUID_DROP, test2))
EOF
	assert_eq '' "$(dropped)"
}

a_declaration_outside_c_sources_or_applet_lines_does_not_count() {
	declare_all_but sed tar
	mkdir -p src/docs
	echo '//applet:IF_SED(APPLET(sed, BB_DIR_BIN, BB_SUID_DROP))' > src/docs/sed.txt
	echo '// applet:IF_TAR(APPLET(tar, BB_DIR_BIN, BB_SUID_DROP))' > src/docs/tar.c
	assert_eq 'sed
tar' "$(dropped)"
}

a_tree_that_declares_nothing_is_no_busybox() {
	mkdir src
	echo 'int main(void) { return 0; }' > src/main.c
	status=0
	out=$(dropped) || status=$?
	[ "$status" -ne 0 ] || fail "passed on a tree with no applets: $out"
}

# checked: the step that checks the variant v/ and keeps its checks.txt, on
# the BusyBox the fakes describe.
checked() {
	PATH="$sandbox/bin:/usr/bin:/bin" "$RECIPE/build-busybox.sh" --check v
}

the_checks_of_a_busybox_that_passes_are_kept_as_they_are_printed() {
	variant
	out=$(checked) || fail "failed: $out"
	assert_eq 'end - every check ran' "$(tail -1 <<< "$out")"
	assert_eq "$out" "$(cat v/checks.txt)"
}

a_busybox_that_fails_a_check_loses_the_checks_it_had() {
	# A rebuild that fails its checks must not leave the passing checks.txt
	# of the build before it.
	ATTRIBUTES=${ATTRIBUTES/VFPv4/VFPv3}
	variant
	printf 'ok - CPU\nend - every check ran\n' > v/checks.txt
	if out=$(checked); then
		fail "passed: $out"
	fi
	assert_contains "$out" 'FAIL - CPU'
	[ ! -e v/checks.txt ] || fail "left a checks.txt: $(cat v/checks.txt)"
}

# verdict <status>: the line the end of a run prints for the variant v/,
# whose process exited with <status> in this run.
verdict() {
	"$RECIPE/build-busybox.sh" --verdict v "$1"
}

# passing: the variant v/ as a run that passed leaves it, with a BusyBox of
# 7 bytes.
passing() {
	mkdir -p v
	printf 1234567 > v/busybox
	printf 'ok - CPU\nok - applets\nend - every check ran\n' > v/checks.txt
}

a_variant_that_passed_in_this_run_is_passed_with_its_size() {
	passing
	assert_eq 'v 7 bytes, passed' "$(verdict 0)"
}

a_variant_that_failed_in_this_run_fails_whatever_checks_txt_says() {
	# The checks.txt of an earlier run, left when this one died before it
	# could remove it.
	passing
	assert_eq 'v failed' "$(verdict 1)"
}

an_empty_checks_txt_is_no_pass() {
	passing
	: > v/checks.txt
	assert_eq 'v failed' "$(verdict 0)"
}

a_missing_checks_txt_is_no_pass() {
	passing
	rm v/checks.txt
	assert_eq 'v failed' "$(verdict 0)"
}

checks_cut_short_are_no_pass() {
	passing
	printf 'ok - CPU\nok - applets\n' > v/checks.txt
	assert_eq 'v failed' "$(verdict 0)"
}

checks_with_a_failure_are_no_pass() {
	passing
	printf 'ok - CPU\nFAIL - applets: 1 missing: sed\nend - every check ran\n' > v/checks.txt
	assert_eq 'v failed' "$(verdict 0)"
}

an_unreadable_checks_txt_gives_no_pass() {
	passing
	chmod 000 v/checks.txt
	out=$(verdict 0 2>&1) && fail "a verdict on an unreadable checks.txt: $out"
	assert_not_contains "$out" passed
}

# Fault injection: each tool a step runs is shimmed so that one call of it
# fails, with status 2 and nothing printed, the way a tool that cannot read
# its input does.

# faults <setup> <step> <judge> <tool>...: runs the function <step> once
# without a fault, which must succeed, then once per call it made of each
# tool, with that call failed. <setup> makes the sandbox before each run, and
# <judge> <tool>:<n> <status> <output> judges each faulted run.
faults() {
	local setup=$1 step=$2 judge=$3 tool n calls out status faults=0
	shift 3
	"$setup"
	shims "$@"
	rm -f counts/*
	out=$(FAULT_AT='' "$step" 2>&1) || fail "failed without a fault: $out"
	mkdir calls
	cp counts/* calls/
	for tool; do
		[ -f "calls/$tool" ] || fail "the step never calls $tool: no fault is injected"
		read -r calls < "calls/$tool"
		for ((n = 1; n <= calls; n++)); do
			"$setup"
			rm -f counts/*
			status=0
			out=$(FAULT_AT=$tool:$n "$step" 2>&1) || status=$?
			"$judge" "$tool:$n" "$status" "$out"
			faults=$((faults + 1))
		done
	done
	echo "$faults faults injected"
}

shimmed_check() {
	PATH="$sandbox/shims:$sandbox/bin:/usr/bin:/bin" "$RECIPE/build-busybox.sh" --check v
}

no_checks_txt() {
	[ "$2" -ne 0 ] || fail "exit 0 with $1 failed: $3"
	[ ! -e v/checks.txt ] || fail "left a checks.txt with $1 failed: $(cat v/checks.txt)"
	[ ! -e v/checks.txt.new ] || fail "left a checks.txt.new with $1 failed"
}

a_tool_that_fails_in_the_check_never_leaves_checks_txt() {
	faults variant shimmed_check no_checks_txt arm-linux-gnueabihf-readelf \
		arm-linux-gnueabihf-objdump qemu-arm-static awk grep dirname rm mv
}

shimmed_verdict() {
	PATH="$sandbox/shims:/usr/bin:/bin" "$RECIPE/build-busybox.sh" --verdict v 0
}

no_pass() {
	[ "$2" -ne 0 ] || fail "exit 0 with $1 failed: $3"
	assert_not_contains "$3" passed
}

a_tool_that_fails_in_the_verdict_never_leaves_a_pass() {
	faults passing shimmed_verdict no_pass dirname cat awk wc
}

the_default_build_is_the_shipped_o2_alone() {
	assert_eq O2 "$("$RECIPE/build-busybox.sh" --plan)"
}

the_all_build_is_the_six_variants() {
	assert_eq 'Os O2 O3 Os-lto O2-lto O3-lto' "$("$RECIPE/build-busybox.sh" --plan --all)"
}

an_unknown_option_is_refused() {
	status=0
	out=$("$RECIPE/build-busybox.sh" --six 2>&1) || status=$?
	assert_eq 2 "$status"
	assert_contains "$out" 'usage: build-busybox.sh [--all]'
}

it "builds the shipped O2 alone by default" the_default_build_is_the_shipped_o2_alone
it "builds the six variants with --all" the_all_build_is_the_six_variants
it "refuses an option it does not know" an_unknown_option_is_refused
it "drops none when the source declares every applet" a_source_that_declares_every_applet_drops_none
it "lists the applets a source lacks, in the order of 1.20.2" the_applets_a_source_lacks_are_listed_in_the_order_of_1_20_2
it "reads declarations padded, nested or renamed" declarations_padded_nested_or_renamed_are_read
it "counts no declaration outside C sources or //applet: lines" a_declaration_outside_c_sources_or_applet_lines_does_not_count
it "fails on a tree that declares no applet" a_tree_that_declares_nothing_is_no_busybox
it "keeps the checks of a BusyBox that passes as they are printed" the_checks_of_a_busybox_that_passes_are_kept_as_they_are_printed
it "takes the checks.txt of a BusyBox that fails a check away" a_busybox_that_fails_a_check_loses_the_checks_it_had
it "passes a variant that passed in this run, with its size" a_variant_that_passed_in_this_run_is_passed_with_its_size
it "fails a variant that failed in this run, whatever checks.txt says" a_variant_that_failed_in_this_run_fails_whatever_checks_txt_says
it "gives no pass on an empty checks.txt" an_empty_checks_txt_is_no_pass
it "gives no pass without a checks.txt" a_missing_checks_txt_is_no_pass
it "gives no pass on checks cut short" checks_cut_short_are_no_pass
it "gives no pass on checks with a failure" checks_with_a_failure_are_no_pass
it "gives no pass on an unreadable checks.txt" an_unreadable_checks_txt_gives_no_pass
it "never leaves a checks.txt when a tool the check runs fails" a_tool_that_fails_in_the_check_never_leaves_checks_txt
it "never passes a variant when a tool the verdict runs fails" a_tool_that_fails_in_the_verdict_never_leaves_a_pass

finish
