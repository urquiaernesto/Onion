#!/bin/bash
# The Parity harness: what it takes for a Port to pass against its Reference
# captures, and how those captures are taken. The programs here are shell
# scripts and nothing runs under qemu.

. "$(dirname "$0")/lib.sh"

parity() {
	PARITY_PORTS=$PWD/ports PARITY_BIN=$PWD/bin PARITY_RUNNER=env \
		with_fakes "$ROOT/tools/parity.sh" "$@"
}

# program <name>: a built program, its body read from stdin.
program() {
	mkdir -p bin
	{
		echo '#!/bin/sh'
		cat
	} > "bin/$1"
	chmod +x "bin/$1"
}

# a_case <port> <case>: a case of that Port, its body read from stdin.
a_case() {
	mkdir -p "ports/$1/parity/cases"
	cat > "ports/$1/parity/cases/$2.sh"
}

# captured <port> <case> <status>: its Reference capture, stdout from stdin.
captured() {
	mkdir -p "ports/$1/parity/reference"
	cat > "ports/$1/parity/reference/$2.stdout"
	echo "$3" > "ports/$1/parity/reference/$2.status"
}

# greet: a Port that prints a greeting, with one case and its capture.
greet() {
	program greet <<-'EOF'
		echo "hello $1"
	EOF
	a_case greet world <<-'EOF'
		greet world
	EOF
	captured greet world 0 <<-'EOF'
		hello world
	EOF
}

same_output_and_status_pass() {
	greet

	out=$(parity check) || fail "check failed: $out"

	assert_contains "$out" "ok - greet: world"
}

different_output_fails() {
	greet
	program greet <<-'EOF'
		echo "hi $1"
	EOF

	if out=$(parity check 2>&1); then
		fail "check passed: $out"
	fi

	assert_contains "$out" "not ok - greet: world"
	assert_contains "$out" "-hello world"
	assert_contains "$out" "+hi world"
}

different_status_fails() {
	greet
	program greet <<-'EOF'
		echo "hello $1"
		exit 3
	EOF

	if out=$(parity check 2>&1); then
		fail "check passed: $out"
	fi

	assert_contains "$out" "not ok - greet: world"
	assert_contains "$out" "status 3, the Reference capture has 0"
}

log_never_counts() {
	greet
	program greet <<-'EOF'
		echo "a different log line" >&2
		echo "hello $1"
	EOF

	parity check > /dev/null 2>&1 || fail "check failed over stderr"
}

case_without_a_capture_fails() {
	greet
	a_case greet nobody <<-'EOF'
		greet
	EOF

	if out=$(parity check 2>&1); then
		fail "check passed: $out"
	fi

	assert_contains "$out" "ok - greet: world"
	assert_contains "$out" "not ok - greet: nobody"
	assert_contains "$out" "no Reference capture"
}

capture_without_a_case_fails() {
	greet
	captured greet gone 0 < /dev/null

	if out=$(parity check 2>&1); then
		fail "check passed: $out"
	fi

	assert_contains "$out" "not ok - greet: gone"
	assert_contains "$out" "no case"
}

port_that_was_not_built_fails() {
	greet
	rm bin/greet

	if out=$(parity check 2>&1); then
		fail "check passed: $out"
	fi

	assert_contains "$out" "not ok - greet"
	assert_contains "$out" "not built"
}

each_case_starts_in_an_empty_directory() {
	program touch-and-list <<-'EOF'
		touch "$1"
		ls
	EOF
	a_case touch-and-list first <<-'EOF'
		touch-and-list one
	EOF
	a_case touch-and-list second <<-'EOF'
		touch-and-list two
	EOF
	captured touch-and-list first 0 <<-'EOF'
		one
	EOF
	captured touch-and-list second 0 <<-'EOF'
		two
	EOF

	out=$(parity check 2>&1) || fail "a case saw what another left: $out"
}

one_failing_port_does_not_hide_the_others() {
	greet
	program shout <<-'EOF'
		echo HEY
	EOF
	a_case shout loud <<-'EOF'
		shout
	EOF
	captured shout loud 0 <<-'EOF'
		HEY
	EOF
	program greet <<-'EOF'
		exit 1
	EOF

	if out=$(parity check 2>&1); then
		fail "check passed: $out"
	fi

	assert_contains "$out" "not ok - greet: world"
	assert_contains "$out" "ok - shout: loud"
}

only_the_named_ports_are_checked() {
	greet
	program shout <<-'EOF'
		echo HEY
	EOF
	a_case shout loud <<-'EOF'
		shout
	EOF

	out=$(parity check greet 2>&1) || fail "check failed: $out"

	assert_not_contains "$out" "shout"
}

capture_saves_what_the_given_binary_does() {
	program greet <<-'EOF'
		echo "port says hello $1"
	EOF
	a_case greet world <<-'EOF'
		greet world
	EOF
	a_case greet nobody <<-'EOF'
		greet
		exit 4
	EOF
	{
		echo '#!/bin/sh'
		echo 'echo "hello $1"'
	} > the-c
	chmod +x the-c

	parity capture greet "$PWD/the-c" > /dev/null 2>&1 || fail "capture failed"

	assert_eq "hello world" "$(cat ports/greet/parity/reference/world.stdout)"
	assert_eq "0" "$(cat ports/greet/parity/reference/world.status)"
	assert_eq "4" "$(cat ports/greet/parity/reference/nobody.status)"
	if parity check > /dev/null 2>&1; then
		fail "the Port differs from the C and check passed"
	fi
}

capture_drops_the_captures_of_cases_that_are_gone() {
	greet
	captured greet gone 0 < /dev/null

	parity capture greet "$PWD/bin/greet" > /dev/null 2>&1 || fail "capture failed"

	[ ! -e ports/greet/parity/reference/gone.stdout ] || fail "the capture of a deleted case is still there"
	parity check > /dev/null 2>&1 || fail "check failed after capturing"
}

death_by_signal_is_told_from_an_exit() {
	# SIGKILL, because it is the one signal no parent can leave ignored: a
	# shell cannot give a signal that was ignored when it started its default
	# action back, and `ci` starts its steps with SIGPIPE ignored.
	program greet <<-'EOF'
		kill -KILL $$
	EOF
	a_case greet world <<-'EOF'
		greet world
	EOF
	captured greet world 0 < /dev/null

	if out=$(parity check 2>&1); then
		fail "check passed: $out"
	fi

	assert_contains "$out" "status 137, the Reference capture has 0"
}

port_without_cases_is_skipped() {
	greet
	mkdir -p ports/half-ported

	out=$(parity check 2>&1) || fail "check failed: $out"

	assert_contains "$out" "skipped - half-ported: no cases"
}

it "a Port that prints and exits as its Reference capture says passes" same_output_and_status_pass
it "a Port that prints something else fails, and the difference is shown" different_output_fails
it "a Port that exits with another status fails" different_status_fails
it "what a Port writes to stderr never counts" log_never_counts
it "a case that has no Reference capture fails" case_without_a_capture_fails
it "a Reference capture left without its case fails" capture_without_a_case_fails
it "a Port whose binary was not built fails" port_that_was_not_built_fails
it "each case starts in an empty directory of its own" each_case_starts_in_an_empty_directory
it "a failing Port does not hide the result of the others" one_failing_port_does_not_hide_the_others
it "naming Ports checks only those" only_the_named_ports_are_checked
it "capture saves what the given binary prints and how it ends, case by case" capture_saves_what_the_given_binary_does
it "capture drops the Reference captures of cases that no longer exist" capture_drops_the_captures_of_cases_that_are_gone
it "a program killed by a signal does not pass for one that exited" death_by_signal_is_told_from_an_exit
it "a Port that has no cases yet is skipped, and said so" port_without_cases_is_skipped

finish
