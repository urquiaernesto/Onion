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
	local used action
	used=$(sed -n 's/^ *-\{0,1\} *uses: *\([^ ]*\).*/\1/p' "$WORKFLOWS"/*.yml | sort -u)
	[ -n "$used" ] || fail "no action is used at all"
	# Read from a here-string: `fail` inside a pipeline would only leave the
	# pipeline's subshell.
	while read -r action; do
		echo "$action" | grep -Eq '^(actions/(checkout|cache)@[0-9a-f]{40}|\./\.github/workflows/ci\.yml)$' ||
			fail "not allowed, or not pinned by commit: $action"
	done <<< "$used"
}

commands_run_in_the_derived_image() {
	local image platform
	image=$("$SCRIPTS/toolchain.sh" ref)
	platform=$("$SCRIPTS/toolchain.sh" platform)
	fake docker <<EOF
#!/bin/sh
$RECORD
EOF
	with_fakes "$SCRIPTS/in-toolchain.sh" make build

	assert_eq "docker image inspect $image" "$(calls | head -1)"
	echo "$(calls | tail -1)" | grep -Eq "^docker run .* $image .*make build\$" ||
		fail "not run in the derived image: $(calls)"
	[ -n "$platform" ] || fail "toolchain.sh names no platform"
	assert_contains "$(calls | tail -1)" "docker run --rm --platform $platform "
	# The C reads directories with 32-bit offsets, which under qemu only a
	# tmpfs gives it.
	assert_contains "$(calls | tail -1)" "--tmpfs /tmp:exec"
}

the_bound_of_an_emulated_run_reaches_the_image() {
	fake docker <<EOF
#!/bin/sh
$RECORD
EOF
	RUN_ARM_TIMEOUT=7 with_fakes "$SCRIPTS/in-toolchain.sh" make parity

	assert_contains "$(calls | tail -1)" " -e RUN_ARM_TIMEOUT "
}

every_base_image_is_pinned_by_digest() {
	local from line
	from=$(grep '^FROM ' "$ROOT/Dockerfile")
	assert_contains "$from" "FROM aemiii91/miyoomini-toolchain@sha256:"
	while read -r line; do
		echo "$line" | grep -Eq '^FROM [^ ]+@sha256:[0-9a-f]{64}( AS [a-z]+)?$' ||
			fail "not pinned by digest: $line"
	done <<< "$from"
	if grep -n "miyoomini-toolchain" "$WORKFLOWS"/*.yml "$SCRIPTS"/*.sh; then
		fail "Upstream's image is named outside the Dockerfile"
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

ci_cancels_only_a_superseded_pull_request_run() {
	# A new push to a pull request cancels the run it supersedes. Every
	# other run, a push to main or candidate calling ci, is a group of its
	# own: called by candidate, ci sees candidate's event and run, so neither
	# can cancel the other or a pull request's run.
	local concurrency
	concurrency=$(sed -n '/^concurrency:$/,/^[^ ]/p' "$WORKFLOWS/ci.yml")
	[ -n "$concurrency" ] || fail "ci has no concurrency group"
	assert_contains "$concurrency" "group: ci-\${{ github.event_name == 'pull_request' && format('pr-{0}', github.event.pull_request.number) || format('run-{0}', github.run_id) }}"
	assert_contains "$concurrency" "cancel-in-progress: true"
	if grep -n "concurrency" "$WORKFLOWS"/candidate.yml "$WORKFLOWS"/promote.yml "$WORKFLOWS"/upstream-check.yml; then
		fail "another workflow has a concurrency group that could meet ci's"
	fi
}

ci_checks_the_c() {
	local ci
	ci=$(cat "$WORKFLOWS/ci.yml")
	assert_contains "$ci" "in-toolchain.sh --cross make build"
	assert_contains "$ci" "in-toolchain.sh make static-analysis"
	assert_contains "$ci" "in-toolchain.sh make test"
}

# jobs_of <workflow>: its jobs, one per line.
jobs_of() {
	awk '/^jobs:/ { on = 1; next } on && /^  [a-z_]+:$/ { sub(/:/, ""); print $1 }' "$WORKFLOWS/$1"
}

# job <workflow> <job>: the text of that job.
job() {
	awk -v name="  $2:" '$0 == name { on = 1; print; next } on && /^  [a-z_]+:$/ { on = 0 } on' "$WORKFLOWS/$1"
}

ci_checks_the_rust() {
	local ci
	ci=$(cat "$WORKFLOWS/ci.yml")
	assert_contains "$ci" "in-toolchain.sh cargo fmt --check"
	assert_contains "$ci" "in-toolchain.sh cargo clippy --locked --all-targets --target armv7-unknown-linux-gnueabihf -- -D warnings"
	assert_contains "$ci" "in-toolchain.sh cargo test --locked --target armv7-unknown-linux-gnueabihf"
}

ci_runs_make_parity() {
	assert_contains "$(job ci.yml parity)" "run: make parity"
}

only_ci_pushes_the_image() {
	local name
	assert_contains "$(job ci.yml toolchain)" "toolchain.sh publish"
	assert_contains "$(job ci.yml toolchain)" "packages: write"
	if grep -ln "toolchain.sh publish\|docker push" "$WORKFLOWS"/*.yml "$SCRIPTS"/*.sh "$ROOT/Makefile" "$ROOT/ports.mk" |
		grep -v -e '/ci\.yml$' -e '/toolchain\.sh$'; then
		fail "something besides ci can push the image"
	fi
	# Every job that uses the image waits for it, so it is built once.
	for name in $(jobs_of ci.yml); do
		job ci.yml "$name" | grep -q "in-toolchain.sh\|make parity" || continue
		job ci.yml "$name" | grep -q "needs: toolchain" || fail "$name does not wait for the image"
	done
}

image_is_pulled_as_the_workflow() {
	# The image is private until the driver makes it public, so every
	# workflow that uses it logs in with its own token and may read packages.
	local workflow
	for workflow in ci.yml candidate.yml; do
		assert_contains "$(cat "$WORKFLOWS/$workflow")" 'GHCR_TOKEN: ${{ github.token }}'
	done
	assert_contains "$(sed -n '/^permissions:/,/^$/p' "$WORKFLOWS/ci.yml")" "packages: read"
	assert_contains "$(job candidate.yml publish)" "packages: read"
}

candidate_grants_ci_what_it_needs() {
	# A called workflow gets no more than its caller's job grants.
	assert_contains "$(job candidate.yml ci)" "packages: write"
	assert_contains "$(job candidate.yml ci)" "contents: read"
}

ci_ends_in_one_check_that_needs_every_job() {
	local jobs others needed
	jobs=$(jobs_of ci.yml)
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
it "commands run in the derived toolchain image, made available first, with /tmp in memory" commands_run_in_the_derived_image
it "RUN_ARM_TIMEOUT set on the development machine reaches the derived image" the_bound_of_an_emulated_run_reaches_the_image
it "the Dockerfile pins Upstream's image and every other base by digest" every_base_image_is_pinned_by_digest
it "the cross-compiler environment is loaded only when asked for" cross_environment_is_asked_for
it "ci runs on every pull request and push to main, with no path filter, and can be called" ci_runs_on_every_change
it "a push to a pull request cancels the ci run it supersedes, and no other run is ever cancelled" ci_cancels_only_a_superseded_pull_request_run
it "ci builds the C, runs cppcheck and runs the C test" ci_checks_the_c
it "ci checks the Rust format, runs Clippy with warnings as errors and runs the tests for ARM" ci_checks_the_rust
it "ci runs make parity, the command a developer runs" ci_runs_make_parity
it "only ci pushes the derived image, in a job the others wait for" only_ci_pushes_the_image
it "workflows pull the derived image with their own token" image_is_pulled_as_the_workflow
it "candidate grants ci the permission to push the image" candidate_grants_ci_what_it_needs
it "ci ends in one check named ci that fails unless every other job passed" ci_ends_in_one_check_that_needs_every_job
it "candidate is manual, calls ci, checks its gates, publishes and re-enables the Upstream check" candidate_is_manual_and_calls_ci
it "promote is manual, takes the version and the confirmation, and builds nothing" promote_is_manual_with_its_two_inputs
it "upstream-check runs weekly at an off-peak minute and by hand, and may write issues" upstream_check_is_weekly_and_manual

finish
