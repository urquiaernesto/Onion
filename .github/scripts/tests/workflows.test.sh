#!/bin/bash
# What can be said about the workflows without running them on GitHub:
# which exist, what they are allowed to use and when they run. What they
# decide is in the scripts they call, tested beside this file.

. "$(dirname "$0")/lib.sh"

WORKFLOWS=$ROOT/.github/workflows

# triggers <workflow>: the events under its `on:` key, one per line.
triggers() {
	awk '/^on:/ { on = 1; next } /^[^ #]/ { on = 0 } on && /^  [a-z_]+:/ { sub(/:.*/, ""); print $1 }' \
		"$WORKFLOWS/$1"
}

only_the_forks_four_exist() {
	assert_eq "candidate.yml ci.yml promote.yml upstream-check.yml" "$(ls "$WORKFLOWS" | tr '\n' ' ' | sed 's/ $//')"
}

actions_are_checkout_and_cache_by_commit() {
	local used
	used=$(sed -n 's/^ *-\{0,1\} *uses: *\([^ ]*\).*/\1/p' "$WORKFLOWS"/*.yml | sort -u)
	[ -n "$used" ] || fail "no action is used at all"
	echo "$used" | while read -r action; do
		echo "$action" | grep -Eq '^(actions/(checkout|cache)@[0-9a-f]{40}|\./\.github/workflows/ci\.yml)$' ||
			fail "not allowed, or not pinned by commit: $action"
	done
}

toolchain_image_is_pinned_by_digest() {
	fake docker <<EOF
#!/bin/sh
$RECORD
EOF
	with_fakes "$SCRIPTS/in-toolchain.sh" make build

	echo "$(calls)" | grep -Eq '^docker run .* aemiii91/miyoomini-toolchain@sha256:[0-9a-f]{64} .*make build$' ||
		fail "not run in the image by digest: $(calls)"
	if grep -n "miyoomini-toolchain:" "$WORKFLOWS"/*.yml "$SCRIPTS"/*.sh; then
		fail "the image is named by tag"
	fi
}

cross_environment_is_asked_for() {
	fake docker <<EOF
#!/bin/sh
$RECORD
EOF
	with_fakes "$SCRIPTS/in-toolchain.sh" make test
	assert_not_contains "$(calls)" "/root/.bashrc"
	with_fakes "$SCRIPTS/in-toolchain.sh" --cross make build
	assert_contains "$(calls)" "/root/.bashrc"
}

ci_runs_on_every_change() {
	assert_eq "pull_request push workflow_call" "$(triggers ci.yml | sort | tr '\n' ' ' | sed 's/ $//')"
	assert_not_contains "$(cat "$WORKFLOWS/ci.yml")" "paths"
	grep -A1 '^  push:' "$WORKFLOWS/ci.yml" | grep -q 'branches: \[main\]' || fail "push is not limited to main"
	if grep -A1 '^  pull_request:' "$WORKFLOWS/ci.yml" | grep -q 'branches'; then
		fail "pull requests are filtered by branch"
	fi
}

ci_checks_the_c() {
	local ci
	ci=$(cat "$WORKFLOWS/ci.yml")
	assert_contains "$ci" "in-toolchain.sh --cross make build"
	assert_contains "$ci" "in-toolchain.sh make static-analysis"
	assert_contains "$ci" "in-toolchain.sh make test"
}

ci_ends_in_one_check_that_needs_every_job() {
	local jobs others needed
	jobs=$(awk '/^jobs:/ { on = 1; next } on && /^  [a-z_]+:$/ { sub(/:/, ""); print $1 }' "$WORKFLOWS/ci.yml")
	others=$(echo "$jobs" | grep -vx ci | sort | tr '\n' ' ' | sed 's/ $//')
	needed=$(awk '/^  ci:$/ { on = 1 } on && /needs:/ { print; exit }' "$WORKFLOWS/ci.yml" |
		sed 's/.*\[\(.*\)\].*/\1/' | tr -d ' ' | tr ',' '\n' | sort | tr '\n' ' ' | sed 's/ $//')
	[ -n "$others" ] || fail "ci has no job besides the gate"
	assert_eq "$others" "$needed"
	awk '/^  ci:$/ { on = 1 } on' "$WORKFLOWS/ci.yml" | grep -q 'if: always()' ||
		fail "the gate is skipped, and so passes, when a job fails"
}

candidate_is_manual_and_calls_ci() {
	local candidate
	candidate=$(cat "$WORKFLOWS/candidate.yml")
	assert_eq "workflow_dispatch" "$(triggers candidate.yml)"
	assert_contains "$candidate" "uses: ./.github/workflows/ci.yml"
	assert_contains "$candidate" "candidate-gates.sh"
	assert_contains "$candidate" "candidate-publish.sh"
	assert_contains "$candidate" "gh workflow enable upstream-check.yml"
}

promote_is_manual_with_its_two_inputs() {
	local promote
	promote=$(cat "$WORKFLOWS/promote.yml")
	assert_eq "workflow_dispatch" "$(triggers promote.yml)"
	assert_contains "$promote" "      version:"
	assert_contains "$promote" "      confirmed:"
	assert_contains "$promote" "promote.sh"
	assert_not_contains "$promote" "make"
}

upstream_check_is_weekly_and_manual() {
	local check minute hour day month weekday
	check=$(cat "$WORKFLOWS/upstream-check.yml")
	assert_eq "schedule workflow_dispatch" "$(triggers upstream-check.yml | sort | tr '\n' ' ' | sed 's/ $//')"
	assert_contains "$check" "issues: write"
	assert_contains "$check" "upstream-check.sh"
	read -r minute hour day month weekday <<-EOF
		$(sed -n "s/.*cron: *'\(.*\)'.*/\1/p" "$WORKFLOWS/upstream-check.yml")
	EOF
	assert_eq "* *" "$day $month"
	case "$weekday" in [0-6]) ;; *) fail "not weekly: day of week is '$weekday'" ;; esac
	case "$hour" in '' | *[!0-9]*) fail "not once a day: hour is '$hour'" ;; esac
	case "$minute" in '' | *[!0-9]*) fail "not a single minute: '$minute'" ;; esac
	[ $((minute % 15)) -ne 0 ] || fail "minute $minute is a peak minute"
}

it "the Fork's four workflows exist and Upstream's are gone" only_the_forks_four_exist
it "the only actions used are checkout and cache, pinned by commit" actions_are_checkout_and_cache_by_commit
it "commands run in Upstream's toolchain image pinned by digest" toolchain_image_is_pinned_by_digest
it "the cross-compiler environment is loaded only when asked for" cross_environment_is_asked_for
it "ci runs on every pull request and push to main, with no path filter, and can be called" ci_runs_on_every_change
it "ci builds the C, runs cppcheck and runs the C test" ci_checks_the_c
it "ci ends in one check named ci that fails unless every other job passed" ci_ends_in_one_check_that_needs_every_job
it "candidate is manual, calls ci, checks its gates, publishes and re-enables the Upstream check" candidate_is_manual_and_calls_ci
it "promote is manual, takes the version and the confirmation, and builds nothing" promote_is_manual_with_its_two_inputs
it "upstream-check runs weekly at an off-peak minute and by hand, and may write issues" upstream_check_is_weekly_and_manual

finish
