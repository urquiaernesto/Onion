#!/bin/bash
# The weekly Upstream check: one issue that lists what Upstream has and the
# Fork has not merged, grouped by what a Sync will have to do with it.

. "$(dirname "$0")/lib.sh"

check() {
	with_fakes "$SCRIPTS/upstream-check.sh" main refs/remotes/upstream/main \
		https://github.com/OnionUI/Onion > /dev/null 2>&1 || fail "the check failed"
}

# The Fork as it is mid-migration: `tree` ported (its C deleted, its Port
# under ports/), `keymon` and the shared C still in src/.
fork_with_one_port() {
	fork_repo
	commit "Upstream C" src/tree/tree.c src/keymon/keymon.c src/common/utils/file.c \
		include/cjson/cJSON.c test/test_infoPanel.cpp
	git update-ref refs/remotes/upstream/main main
	git rm -q -r src/tree
	commit "Port tree" ports/tree/src/main.rs
}

# upstream <subject> <path>...: a new commit on Upstream's main.
upstream() {
	git checkout -q -B upstream-work refs/remotes/upstream/main
	commit "$@"
	git update-ref refs/remotes/upstream/main HEAD
	git checkout -q main
}

# section <heading>: the lines of the issue body under that heading.
section() {
	awk -v heading="## $1" '$0 == heading { on = 1; next } /^## / { on = 0 } on && NF' "$GITHUB/issue-body"
}

nothing_new_opens_nothing() {
	fork_with_one_port
	check
	assert_eq "" "$(calls)"
}

commits_are_listed_in_three_groups() {
	fork_with_one_port
	upstream "Fix tree depth" src/tree/tree.c
	upstream "Fix keymon hotkey" src/keymon/keymon.c
	upstream "Tidy runtime" static/build/.tmp_update/runtime.sh

	check

	assert_contains "$(section "Touches ported C")" "Fix tree depth"
	assert_contains "$(section "Touches C not yet ported")" "Fix keymon hotkey"
	assert_contains "$(section "Shell or other only")" "Tidy runtime"
	assert_eq 3 "$(grep -c '^- ' "$GITHUB/issue-body")"
}

shared_c_counts_as_ported() {
	fork_with_one_port
	upstream "Harden file_read" src/common/utils/file.c

	check

	assert_contains "$(section "Touches ported C")" "Harden file_read"
}

a_commit_goes_in_the_group_that_asks_most_of_a_sync() {
	fork_with_one_port
	upstream "Change tree and its caller" static/build/.tmp_update/runtime.sh src/keymon/keymon.c src/tree/tree.c
	upstream "Change shared C and keymon" src/common/utils/file.c src/keymon/keymon.c
	upstream "Change keymon and its script" static/build/.tmp_update/runtime.sh src/keymon/keymon.c

	check

	assert_contains "$(section "Touches ported C")" "Change tree and its caller"
	assert_contains "$(section "Touches ported C")" "Change shared C and keymon"
	assert_contains "$(section "Touches C not yet ported")" "Change keymon and its script"
	assert_eq 3 "$(grep -c '^- ' "$GITHUB/issue-body")"
}

a_new_upstream_program_is_c_not_yet_ported() {
	fork_with_one_port
	upstream "Add a program" src/newProgram/newProgram.c

	check

	assert_contains "$(section "Touches C not yet ported")" "Add a program"
}

c_outside_src_is_grouped_too() {
	fork_with_one_port
	git rm -q -r test
	commit "Port infoPanel, whose test goes with its C" ports/infoPanel/src/main.rs
	upstream "Update cJSON" include/cjson/cJSON.c
	upstream "Extend the infoPanel test" test/test_infoPanel.cpp

	check

	assert_contains "$(section "Touches C not yet ported")" "Update cJSON"
	assert_contains "$(section "Touches ported C")" "Extend the infoPanel test"
}

ported_programs_are_named() {
	fork_with_one_port
	upstream "Fix depth and its caller" src/tree/tree.c src/keymon/keymon.c static/build/.tmp_update/runtime.sh
	sha=$(git rev-parse refs/remotes/upstream/main)

	check

	assert_eq "- [\`$(echo "$sha" | cut -c1-7)\`](https://github.com/OnionUI/Onion/commit/$sha) \`Fix depth and its caller\` (keymon, tree)" \
		"$(section "Touches ported C" | grep '^- ')"
}

first_report_opens_an_issue_for_triage() {
	fork_with_one_port
	upstream "Tidy runtime" static/build/.tmp_update/runtime.sh

	check

	created=$(grep '^gh issue create ' "$CALLS")
	assert_contains "$created" "--label needs-triage"
	assert_not_contains "$(calls)" "gh issue edit"
}

later_report_updates_the_open_issue() {
	fork_with_one_port
	upstream "Tidy runtime" static/build/.tmp_update/runtime.sh
	echo 57 > "$GITHUB/open-issue"

	check

	assert_contains "$(calls)" "gh issue edit 57 "
	assert_not_contains "$(calls)" "gh issue create"
	assert_contains "$(section "Shell or other only")" "Tidy runtime"
}

subjects_cannot_mention_or_link() {
	fork_with_one_port
	upstream 'Thanks @someone, fixes #12 with `code`' static/build/.tmp_update/runtime.sh

	check

	assert_contains "$(section "Shell or other only")" "\`Thanks @someone, fixes #12 with 'code'\`"
}

it "nothing is opened when the Fork holds everything Upstream has" nothing_new_opens_nothing
it "new Upstream commits are listed in three groups" commits_are_listed_in_three_groups
it "a change to the shared C counts as touching ported C" shared_c_counts_as_ported
it "a commit is listed once, in the group that asks most of a Sync" a_commit_goes_in_the_group_that_asks_most_of_a_sync
it "a program Upstream adds is C not yet ported" a_new_upstream_program_is_c_not_yet_ported
it "C outside src is grouped as C, ported once the Fork has deleted it" c_outside_src_is_grouped_too
it "each commit links to Upstream and names the C it touches" ported_programs_are_named
it "the first report opens an issue labelled needs-triage" first_report_opens_an_issue_for_triage
it "a later report updates the issue that is still open" later_report_updates_the_open_issue
it "a commit subject is quoted so it cannot mention a person or link an issue" subjects_cannot_mention_or_link

finish
