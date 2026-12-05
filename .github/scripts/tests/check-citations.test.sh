#!/bin/bash
# The citation check run on an issue body before `gh issue create`: every
# repo file the body cites has to exist on GitHub, read here as the
# remote-tracking refs of a bare repository standing in for the Fork.

. "$(dirname "$0")/lib.sh"

# check <body>: runs the check on the body without fetching; keeps what it
# prints in $output and its exit status in $status.
check() {
	status=0
	output=$(printf '%s\n' "$1" | CITATIONS_NO_FETCH=1 "$SCRIPTS/check-citations.sh" 2>&1) || status=$?
}

# fork_with_notes: the Fork with a research note on main, fetched.
fork_with_notes() {
	fork_repo
	commit "Add a note" docs/research/note.md third-party/lib/README
	git push -q origin main
	git fetch -q origin
}

a_cited_path_on_main_passes() {
	fork_with_notes
	check 'See `docs/research/note.md` and `third-party/lib`.'
	assert_eq 0 "$status"
}

a_cited_path_missing_from_main_fails() {
	fork_with_notes
	check 'See `docs/research/gone.md`.'
	assert_eq 1 "$status"
	assert_contains "$output" "docs/research/gone.md"
	assert_contains "$output" "origin/main"
}

a_path_with_a_leading_dot_slash_is_checked() {
	fork_with_notes
	check 'See `./docs/research/note.md` and `./docs/research/gone.md`.'
	assert_eq 1 "$status"
	assert_contains "$output" "missing: docs/research/gone.md"
	assert_not_contains "$output" "note.md"
}

backticks_that_are_not_repo_paths_are_ignored() {
	fork_with_notes
	check 'Run `colima start`, build with `-O2`, see `README` and `src/missing.c`.'
	assert_eq 0 "$status"
	assert_eq "" "$output"
}

a_line_or_anchor_suffix_is_stripped() {
	fork_with_notes
	check 'See `docs/research/note.md:42`, `docs/research/note.md:3-9` and `docs/research/note.md#fog`.'
	assert_eq 0 "$status"
}

a_github_line_or_column_suffix_is_stripped() {
	fork_with_notes
	check 'See `docs/research/note.md:L12`, `docs/research/note.md:12:3` and `docs/research/note.md#L5-L9`.'
	assert_eq 0 "$status"
	assert_eq "" "$output"
}

placeholders_and_globs_are_skipped() {
	fork_with_notes
	check 'Write `docs/research/<topic>.md`, list `docs/*.md`, use `docs/$NAME`, run `docs/x.sh --flag`.'
	assert_eq 0 "$status"
	assert_eq "" "$output"
}

an_unreadable_body_file_is_a_usage_error() {
	fork_with_notes
	status=0
	output=$(CITATIONS_NO_FETCH=1 "$SCRIPTS/check-citations.sh" "$sandbox/no-such-body.md" 2>&1) || status=$?
	assert_eq 2 "$status"
	assert_contains "$output" "no-such-body.md"
}

more_than_one_argument_is_a_usage_error() {
	fork_with_notes
	echo 'See `docs/research/note.md`.' > "$sandbox/body.md"
	status=0
	output=$(CITATIONS_NO_FETCH=1 "$SCRIPTS/check-citations.sh" "$sandbox/body.md" "$sandbox/body.md" 2>&1) || status=$?
	assert_eq 2 "$status"
	assert_contains "$output" "usage:"
}

# research_branch: a note pushed on research/console-2026-12-01 only.
research_branch() {
	git checkout -q -b research/console-2026-12-01
	commit "Research" docs/research/console/notes.md
	git push -q origin research/console-2026-12-01
	git checkout -q main
	git fetch -q origin
}

a_url_on_a_branch_with_a_slash_passes() {
	fork_with_notes
	research_branch
	check 'See [notes](https://github.com/URQUIAERNESTO/onion/blob/research/console-2026-12-01/docs/research/console/notes.md#L4) and https://github.com/urquiaernesto/Onion/tree/research/console-2026-12-01/docs/research.'
	assert_eq 0 "$status"
}

a_url_in_any_case_is_checked() {
	fork_with_notes
	check 'See HTTPS://GitHub.com/URQUIAERNESTO/Onion/BLOB/main/docs/research/note.md'
	assert_eq 0 "$status"
	assert_eq "" "$output"
}

a_url_to_a_path_missing_from_its_branch_fails() {
	fork_with_notes
	research_branch
	check 'See https://github.com/urquiaernesto/Onion/blob/research/console-2026-12-01/docs/research/console/gone.md'
	assert_eq 1 "$status"
	assert_contains "$output" "docs/research/console/gone.md"
	assert_contains "$output" "origin/research/console-2026-12-01"
}

# The branch was fetched once and has since been deleted on GitHub: the
# check's own fetch prunes it. The remote is the local bare repository.
a_url_on_a_vanished_branch_fails() {
	fork_with_notes
	research_branch
	git -C "$sandbox/origin.git" branch -q -D research/console-2026-12-01
	status=0
	output=$(printf '%s\n' 'See https://github.com/urquiaernesto/Onion/blob/research/console-2026-12-01/docs/research/console/notes.md' |
		"$SCRIPTS/check-citations.sh" 2>&1) || status=$?
	assert_eq 1 "$status"
	assert_contains "$output" "research/console-2026-12-01/docs/research/console/notes.md"
	assert_contains "$output" "no such ref on origin"
}

a_url_on_a_pushed_commit_passes() {
	fork_with_notes
	check "See https://github.com/urquiaernesto/Onion/blob/$(git rev-parse HEAD)/docs/research/note.md"
	assert_eq 0 "$status"
}

a_url_on_a_commit_only_local_fails() {
	fork_with_notes
	commit "Local only" docs/research/local.md
	local sha
	sha=$(git rev-parse HEAD)
	check "See https://github.com/urquiaernesto/Onion/blob/$sha/docs/research/local.md"
	assert_eq 1 "$status"
	assert_contains "$output" "$sha/docs/research/local.md"
	assert_contains "$output" "no such ref on origin"
}

the_body_can_be_a_file() {
	fork_with_notes
	echo 'See `docs/research/gone.md`.' > "$sandbox/body.md"
	status=0
	output=$(CITATIONS_NO_FETCH=1 "$SCRIPTS/check-citations.sh" "$sandbox/body.md" 2>&1) || status=$?
	assert_eq 1 "$status"
	assert_contains "$output" "docs/research/gone.md"
}

it "passes when every cited path is on main" a_cited_path_on_main_passes
it "fails naming the path and the ref when a cited path is not on main" a_cited_path_missing_from_main_fails
it "checks a path written with a leading ./" a_path_with_a_leading_dot_slash_is_checked
it "ignores backticks whose first component is not at the top of the repo" backticks_that_are_not_repo_paths_are_ignored
it "strips a trailing :<line> or #anchor before checking" a_line_or_anchor_suffix_is_stripped
it "strips a trailing :L<line>, :<line>:<column> or #L<a>-L<b>" a_github_line_or_column_suffix_is_stripped
it "skips placeholders, globs, variables and commands" placeholders_and_globs_are_skipped
it "exits 2 when the body file cannot be read" an_unreadable_body_file_is_a_usage_error
it "exits 2 when given more than one argument" more_than_one_argument_is_a_usage_error
it "checks a URL against its branch, even one with a slash in its name" a_url_on_a_branch_with_a_slash_passes
it "reads a URL whatever the case of its scheme, host, owner and kind" a_url_in_any_case_is_checked
it "fails when a URL cites a path its branch does not have" a_url_to_a_path_missing_from_its_branch_fails
it "fails when a URL cites a branch that is gone from the remote" a_url_on_a_vanished_branch_fails
it "checks a URL on a commit the remote has" a_url_on_a_pushed_commit_passes
it "fails when a URL cites a commit that exists only locally" a_url_on_a_commit_only_local_fails
it "reads the body from a file given as argument" the_body_can_be_a_file

finish
