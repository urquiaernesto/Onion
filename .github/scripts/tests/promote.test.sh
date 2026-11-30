#!/bin/bash
# Promoting the Candidate to stable: the same zip, republished under
# v<version> on the Candidate's commit.

. "$(dirname "$0")/lib.sh"

promote() {
	with_fakes "$SCRIPTS/promote.sh" "$@"
}

promotes() {
	promote "$@" > /dev/null 2>&1 || fail "refused: $*"
}

refuses() {
	local why
	if why=$(promote "$@" 2>&1); then
		fail "promoted: $*"
	fi
	assert_not_contains "$(calls)" "gh release create"
	echo "$why"
}

# candidate <version>: the Fork with that Candidate under latest, and main
# already one commit past it.
candidate() {
	fork_repo
	candidate_commit=$(git rev-parse main)
	git push -q origin main:refs/tags/latest
	mkdir "$GITHUB/latest"
	echo "bytes of build $1" > "$GITHUB/latest/Onion-v$1.zip"
	commit "Later change" later.txt
	git push -q origin main
}

candidate_becomes_stable_unchanged() {
	candidate 4.4.0.1

	promotes 4.4.0.1 true

	created=$(grep '^gh release create ' "$CALLS")
	assert_contains "$created" "gh release create v4.4.0.1 "
	assert_contains "$created" "--target $candidate_commit"
	assert_contains "$created" "--title Onion V4.4.0.1"
	assert_not_contains "$created" "--prerelease"
	assert_not_contains "$created" "--draft"
	cmp -s "$GITHUB/latest/Onion-v4.4.0.1.zip" "$GITHUB/uploaded/Onion-v4.4.0.1.zip" ||
		fail "the stable zip is not the Candidate's"
}

typed_version_must_be_the_candidate() {
	candidate 4.4.0.2
	assert_contains "$(refuses 4.4.0.1 true)" "4.4.0.2"
}

confirmation_is_required() {
	candidate 4.4.0.1
	assert_contains "$(refuses 4.4.0.1 false)" "session"
}

existing_tag_is_never_reused() {
	candidate 4.4.0.1
	git push -q origin main:refs/tags/v4.4.0.1
	assert_contains "$(refuses 4.4.0.1 true)" "v4.4.0.1"
}

there_must_be_a_candidate() {
	fork_repo
	assert_contains "$(refuses 4.4.0.1 true)" "Candidate"
}

it "the Candidate's own zip becomes the release v<version> on the Candidate's commit" candidate_becomes_stable_unchanged
it "promotion is refused when the typed version is not the Candidate under latest" typed_version_must_be_the_candidate
it "promotion is refused without the confirmation of the device session" confirmation_is_required
it "promotion is refused when the tag v<version> exists" existing_tag_is_never_reused
it "promotion is refused when no Candidate is published" there_must_be_a_candidate

finish
