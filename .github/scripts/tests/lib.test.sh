#!/bin/bash
# Tests of lib.sh itself: a test file is written into the sandbox and run,
# and what it prints and how it ends is what is checked.

. "$(dirname "$0")/lib.sh"

# a_test_file: the test file read from stdin, with lib.sh sourced before it
# and `finish` after it.
a_test_file() {
	{
		echo ". '$TESTS_DIR/lib.sh'"
		cat
		echo finish
	} > probe.test.sh
}

a_passing_test_passes() {
	a_test_file <<-'EOF'
		fine() { true; }
		it "is fine" fine
	EOF

	out=$(bash probe.test.sh) || fail "the file failed: $out"

	assert_contains "$out" "ok - is fine"
}

a_failure_fails_the_test() {
	a_test_file <<-'EOF'
		broken() { fail "boom"; }
		it "is broken" broken
	EOF

	if out=$(bash probe.test.sh); then
		fail "the file passed: $out"
	fi

	assert_contains "$out" "not ok - is broken"
	assert_contains "$out" "boom"
}

a_failure_inside_a_pipeline_fails_the_test() {
	# `fail` leaves only the pipeline's subshell, and the function goes on.
	a_test_file <<-'EOF'
		broken() {
			echo line | while read -r line; do
				fail "boom"
			done
			true
		}
		it "is broken" broken
	EOF

	if out=$(bash probe.test.sh); then
		fail "the file passed: $out"
	fi

	assert_contains "$out" "not ok - is broken"
	assert_contains "$out" "boom"
}

a_failure_whose_message_is_swallowed_is_still_shown() {
	a_test_file <<-'EOF'
		broken() {
			words=$(fail "boom")
			true
		}
		it "is broken" broken
	EOF

	if out=$(bash probe.test.sh); then
		fail "the file passed: $out"
	fi

	assert_contains "$out" "not ok - is broken"
	assert_contains "$out" "boom"
}

it "a test whose function succeeds passes" a_passing_test_passes
it "a test that calls fail fails, and says why" a_failure_fails_the_test
it "a failure inside a pipeline fails the test, though the function goes on" a_failure_inside_a_pipeline_fails_the_test
it "a failure whose message was captured is still shown" a_failure_whose_message_is_swallowed_is_still_shown

finish
