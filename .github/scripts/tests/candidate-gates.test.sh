#!/bin/bash
# The gates a Candidate passes before it is published, other than `ci`:
# cut from main, the Sync done, the version new.

. "$(dirname "$0")/lib.sh"

# gates <ref> <version>: the commit is main's head, Upstream is upstream/main.
gates() {
	with_fakes "$SCRIPTS/candidate-gates.sh" "$1" "$(git rev-parse main)" refs/remotes/upstream/main "$2"
}

allows() {
	gates "$@" > /dev/null || fail "refused: $*"
}

refuses() {
	local why
	if why=$(gates "$@" 2>&1); then
		fail "allowed: $*"
	fi
	echo "$why"
}

# The Fork holds everything Upstream has, plus a change of its own.
synced_fork() {
	fork_repo
	git update-ref refs/remotes/upstream/main main
	commit "Fork change" fork.txt
}

# Upstream has a commit the Fork has not merged.
fork_behind_upstream() {
	synced_fork
	git checkout -q -b upstream-work refs/remotes/upstream/main
	commit "Upstream change" upstream.txt
	git update-ref refs/remotes/upstream/main HEAD
	git checkout -q main
}

first_candidate_is_allowed() {
	synced_fork
	allows refs/heads/main 4.4.0.1
}

sync_must_be_done() {
	fork_behind_upstream
	assert_contains "$(refuses refs/heads/main 4.4.0.1)" "Sync"
}

version_must_be_new() {
	synced_fork
	echo "Onion-v4.4.0.1.zip" > "$GITHUB/published"
	assert_contains "$(refuses refs/heads/main 4.4.0.1)" "4.4.0.1"
	allows refs/heads/main 4.4.0.2
}

version_must_beat_every_published_build() {
	synced_fork
	printf '%s\n' Onion-v4.4.0.2.zip Onion-v4.4.0.10.zip Onion-v4.4.0.9.zip > "$GITHUB/published"
	refuses refs/heads/main 4.4.0.3 > /dev/null
	refuses refs/heads/main 4.4.0.10 > /dev/null
	allows refs/heads/main 4.4.0.11
	allows refs/heads/main 4.5.0.1
}

version_must_have_the_forks_form() {
	synced_fork
	assert_contains "$(refuses refs/heads/main 4.5.0-beta-20270101)" "4.5.0-beta-20270101"
}

only_main_is_published() {
	synced_fork
	assert_contains "$(refuses refs/heads/ticket/34 4.4.0.1)" "main"
}

unreadable_releases_refuse() {
	synced_fork
	fake gh <<'EOF'
#!/bin/sh
exit 1
EOF
	refuses refs/heads/main 4.4.0.1 > /dev/null
}

it "the first Candidate is allowed when the Sync is done" first_candidate_is_allowed
it "a Candidate is refused while Upstream has commits the Fork lacks" sync_must_be_done
it "a Candidate is refused when its version was already published" version_must_be_new
it "a Candidate must beat every published build, compared as numbers" version_must_beat_every_published_build
it "a Candidate is refused when its version is not a Fork version" version_must_have_the_forks_form
it "a Candidate is refused from any branch but main" only_main_is_published
it "a Candidate is refused when the Fork's releases cannot be read" unreadable_releases_refuse

finish
