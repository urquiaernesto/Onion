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

named_port_that_does_not_exist_fails() {
	greet

	if out=$(parity check greet gret 2>&1); then
		fail "check passed: $out"
	fi

	assert_contains "$out" "ok - greet: world"
	assert_contains "$out" "not ok - gret"
	assert_contains "$out" "no such Port"
}

captures_of_a_port_with_no_cases_fail() {
	greet
	rm -r ports/greet/parity/cases

	if out=$(parity check 2>&1); then
		fail "check passed: $out"
	fi

	assert_contains "$out" "not ok - greet: world"
	assert_contains "$out" "no case"
	assert_not_contains "$out" "skipped"
}

capture_takes_a_binary_named_from_where_it_is_run() {
	greet
	{
		echo '#!/bin/sh'
		echo 'echo "the C says hello $1"'
	} > the-c
	chmod +x the-c

	out=$(parity capture greet the-c 2>&1) || fail "capture failed: $out"

	assert_eq "the C says hello world" "$(cat ports/greet/parity/reference/world.stdout)"
	assert_eq "0" "$(cat ports/greet/parity/reference/world.status)"
}

capture_without_a_program_changes_nothing() {
	greet

	if out=$(parity capture greet nowhere/the-c 2>&1); then
		fail "capture passed: $out"
	fi

	assert_contains "$out" "not a program"
	assert_eq "hello world" "$(cat ports/greet/parity/reference/world.stdout)"
}

capture_of_a_port_with_no_cases_fails() {
	greet

	if out=$(parity capture gret "$PWD/bin/greet" 2>&1); then
		fail "capture passed: $out"
	fi

	assert_contains "$out" "not ok - gret"
	[ ! -e ports/gret ] || fail "capture left something behind for a Port that does not exist"
}

# panicky: a Port that prints its greeting and then ends the way a panic
# ends in a Port, which is built to abort on one.
panicky() {
	greet
	program greet <<-'EOF'
		echo "hello $1"
		kill -ABRT $$
	EOF
}

panic_fails_a_case_that_would_show_it() {
	panicky

	if out=$(parity check 2>&1); then
		fail "check passed: $out"
	fi

	assert_contains "$out" "not ok - greet: world"
	assert_contains "$out" "panic"
}

panic_behind_a_pipeline_fails() {
	panicky
	a_case greet world <<-'EOF'
		greet world | cat
	EOF

	if out=$(parity check 2>&1); then
		fail "check passed: $out"
	fi

	assert_contains "$out" "not ok - greet: world"
	assert_contains "$out" "panic"
}

panic_in_the_background_fails() {
	panicky
	a_case greet world <<-'EOF'
		greet world &
		wait
	EOF

	if out=$(parity check 2>&1); then
		fail "check passed: $out"
	fi

	assert_contains "$out" "not ok - greet: world"
	assert_contains "$out" "panic"
}

panic_of_one_run_among_many_fails() {
	greet
	program greet <<-'EOF'
		echo "hello $1"
		[ "$1" != nobody ] || kill -ABRT $$
	EOF
	a_case greet world <<-'EOF'
		greet nobody > /dev/null 2>&1
		greet world
	EOF

	if out=$(parity check 2>&1); then
		fail "check passed: $out"
	fi

	assert_contains "$out" "not ok - greet: world"
	assert_contains "$out" "panic"
}

panic_of_one_case_does_not_fail_the_next() {
	panicky
	program greet <<-'EOF'
		echo "hello $1"
		[ "$1" != nobody ] || kill -ABRT $$
	EOF
	a_case greet a-panic <<-'EOF'
		greet nobody | cat
	EOF
	captured greet a-panic 0 <<-'EOF'
		hello nobody
	EOF

	if out=$(parity check 2>&1); then
		fail "check passed: $out"
	fi

	assert_contains "$out" "not ok - greet: a-panic"
	assert_contains "$out" "
ok - greet: world"
}

case_sees_how_the_program_ended() {
	program greet <<-'EOF'
		case "$1" in
			exits) exit 7 ;;
			dies) kill -KILL $$ ;;
		esac
	EOF
	a_case greet endings <<-'EOF'
		greet exits
		echo "exits: $?"
		greet dies
		echo "dies: $?"
		greet fine
		echo "fine: $?"
	EOF
	captured greet endings 0 <<-'EOF'
		exits: 7
		dies: 137
		fine: 0
	EOF

	out=$(parity check 2>&1) || fail "check failed: $out"
}

program_reads_the_stdin_the_case_gives_it() {
	program greet <<-'EOF'
		read -r name
		echo "hello $name"
	EOF
	a_case greet world <<-'EOF'
		echo world | greet
		greet < /dev/null
		greet <<< again &
		wait
	EOF
	captured greet world 0 <<-'EOF'
		hello world
		hello 
		hello again
	EOF

	out=$(parity check 2>&1) || fail "check failed: $out"
}

signal_sent_by_the_case_reaches_the_program() {
	# A signal the parent of the tests left ignored would reach nobody: a
	# shell cannot trap it. The test takes the first one that still kills.
	local signal
	for signal in TERM USR1 USR2 HUP ALRM none; do
		sh -c "kill -$signal \$\$" 2> /dev/null || break
	done
	[ "$signal" != none ] || fail "every signal the test could send is ignored"

	# The program gives up by itself after ten seconds, so a signal that
	# never arrives fails the test instead of hanging it.
	program greet <<-EOF
		trap 'echo "told to end"; exit 5' $signal
		echo ready
		tenths=0
		while [ \$tenths -lt 100 ]; do
			sleep 0.1
			tenths=\$((tenths + 1))
		done
		echo "never told"
	EOF
	a_case greet world <<-EOF
		greet > said &
		until grep -q ready said 2> /dev/null; do sleep 0.1; done
		kill -$signal \$!
		wait \$!
		echo "status \$?"
		cat said
	EOF
	captured greet world 0 <<-'EOF'
		status 5
		ready
		told to end
	EOF

	out=$(parity check 2>&1) || fail "check failed: $out"
}

run_arm_wants_a_binary() {
	if out=$("$ROOT/tools/run-arm.sh" 2>&1); then
		fail "it ran nothing and passed: $out"
	fi

	assert_contains "$out" "usage: run-arm.sh <binary>"
}

# an_emulator: a qemu-arm that passes the loader's check, as on a machine that
# emulates the image, and runs the program itself.
an_emulator() {
	fake qemu-arm <<-'EOF'
		#!/bin/bash
		case " $* " in *" --verify "*) exit 0 ;; esac
		while [ $# -gt 0 ]; do
			case $1 in
				-cpu | -L | -B) shift 2 ;;
				*) break ;;
			esac
		done
		exec "$@"
	EOF
}

run_arm_ends_a_run_that_never_ends() {
	an_emulator
	program hang <<-'EOF'
		exec sleep 600
	EOF
	local status=0 started=$SECONDS

	out=$(RUN_ARM_TIMEOUT=1 with_fakes "$ROOT/tools/run-arm.sh" bin/hang 2>&1) || status=$?

	[ "$status" -ne 0 ] || fail "a run that never ends passed: $out"
	[ $((SECONDS - started)) -lt 10 ] || fail "it took $((SECONDS - started)) seconds to end"
	assert_contains "$out" "sending signal"
}

run_arm_kills_a_run_that_ignores_the_end() {
	# Where qemu hangs, it may not answer SIGTERM either.
	an_emulator
	program hang <<-'EOF'
		trap '' TERM
		while :; do sleep 0.1; done
	EOF
	local status=0 started=$SECONDS

	out=$(RUN_ARM_TIMEOUT=1 with_fakes "$ROOT/tools/run-arm.sh" bin/hang 2>&1) || status=$?

	[ "$status" -ne 0 ] || fail "a run that never ends passed: $out"
	[ $((SECONDS - started)) -lt 15 ] || fail "it took $((SECONDS - started)) seconds to end"
}

run_arm_leaves_a_run_within_its_time_alone() {
	an_emulator
	program greet <<-'EOF'
		read -r name
		echo "hello $name"
		exit 3
	EOF
	local status=0

	out=$(echo world | with_fakes "$ROOT/tools/run-arm.sh" bin/greet 2> /dev/null) || status=$?

	assert_eq "hello world" "$out"
	assert_eq 3 "$status"
}

a_case_whose_run_never_ends_fails_and_is_named() {
	an_emulator
	program hang <<-'EOF'
		exec sleep 600
	EOF
	a_case hang forever <<-'EOF'
		hang
	EOF
	captured hang forever 0 < /dev/null

	if out=$(PARITY_PORTS=$PWD/ports PARITY_BIN=$PWD/bin PARITY_RUNNER=$ROOT/tools/run-arm.sh \
		RUN_ARM_TIMEOUT=1 with_fakes "$ROOT/tools/parity.sh" check 2>&1); then
		fail "check passed: $out"
	fi

	assert_contains "$out" "not ok - hang: forever"
	assert_contains "$out" "sending signal"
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
it "naming a Port that does not exist fails" named_port_that_does_not_exist_fails
it "Reference captures of a Port that has no cases fail, they are not skipped" captures_of_a_port_with_no_cases_fail
it "capture takes a binary named relative to where it is run" capture_takes_a_binary_named_from_where_it_is_run
it "capture of something that is not a program leaves the Reference captures alone" capture_without_a_program_changes_nothing
it "capture of a Port that has no cases fails and leaves nothing behind" capture_of_a_port_with_no_cases_fails
it "a Port that panics fails its case" panic_fails_a_case_that_would_show_it
it "a panic fails the case when a pipeline hides how the program ended" panic_behind_a_pipeline_fails
it "a panic fails the case when the program ran in the background" panic_in_the_background_fails
it "a panic in any run of the program inside a case fails the case" panic_of_one_run_among_many_fails
it "a panic fails its own case and not the ones after it" panic_of_one_case_does_not_fail_the_next
it "a case sees how each run of the program ended: its status, or the signal that killed it" case_sees_how_the_program_ended
it "the program reads the stdin its case gives it, in the background too" program_reads_the_stdin_the_case_gives_it
it "a signal a case sends to the program reaches the program" signal_sent_by_the_case_reaches_the_program
it "run-arm.sh without a binary to run says how it is used and fails" run_arm_wants_a_binary
it "run-arm.sh ends a run that does not end within RUN_ARM_TIMEOUT, and fails" run_arm_ends_a_run_that_never_ends
it "run-arm.sh kills a run that ignores being told to end" run_arm_kills_a_run_that_ignores_the_end
it "run-arm.sh hands a run within its time its stdin and its status" run_arm_leaves_a_run_within_its_time_alone
it "a case whose run of the program never ends fails, named, instead of hanging the check" a_case_whose_run_never_ends_fails_and_is_named

finish
