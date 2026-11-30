#!/bin/bash
# Publishing a Candidate: the tag `latest` moves to its commit and its zip
# becomes the prerelease the beta channel reads.

. "$(dirname "$0")/lib.sh"

publish() {
	with_fakes "$SCRIPTS/candidate-publish.sh" "$@"
}

# built <version>: the Fork with the zip a build of that version leaves.
built() {
	fork_repo
	mkdir release
	echo "bytes of build $1" > "release/Onion-v$1.zip"
}

latest_on_origin() {
	git ls-remote origin refs/tags/latest | cut -f1
}

first_candidate_is_published() {
	built 4.4.0.1
	commit=$(git rev-parse main)

	publish 4.4.0.1 "$commit" release/Onion-v4.4.0.1.zip > /dev/null 2>&1 || fail "publishing failed"

	assert_eq "$commit" "$(latest_on_origin)"
	created=$(grep '^gh release create latest ' "$CALLS")
	assert_contains "$created" "--prerelease"
	assert_contains "$created" "--title Onion V4.4.0.1"
	cmp -s release/Onion-v4.4.0.1.zip "$GITHUB/uploaded/Onion-v4.4.0.1.zip" || fail "the zip was not attached"
	assert_not_contains "$(calls)" "gh release delete"
}

later_candidate_replaces_the_one_under_latest() {
	built 4.4.0.2
	git push -q origin main:refs/tags/latest
	mkdir "$GITHUB/latest"
	touch "$GITHUB/latest/Onion-v4.4.0.1.zip"
	commit "Fork change" fork.txt
	commit=$(git rev-parse main)

	publish 4.4.0.2 "$commit" release/Onion-v4.4.0.2.zip > /dev/null 2>&1 || fail "publishing failed"

	assert_eq "$commit" "$(latest_on_origin)"
	assert_eq "gh release delete latest
gh release create latest" "$(sed -n 's/^\(gh release [cd][a-z]* latest\) .*/\1/p' "$CALLS")"
	[ -f "$GITHUB/uploaded/Onion-v4.4.0.2.zip" ] || fail "the zip was not attached"
}

candidate_keeps_its_release_when_the_tag_cannot_move() {
	built 4.4.0.2
	git push -q origin main:refs/tags/latest
	before=$(latest_on_origin)
	mkdir "$GITHUB/latest"
	touch "$GITHUB/latest/Onion-v4.4.0.1.zip"
	commit "Fork change" fork.txt
	printf '#!/bin/sh\nexit 1\n' > "$sandbox/origin.git/hooks/pre-receive"
	chmod +x "$sandbox/origin.git/hooks/pre-receive"

	if publish 4.4.0.2 "$(git rev-parse main)" release/Onion-v4.4.0.2.zip > /dev/null 2>&1; then
		fail "published although the tag did not move"
	fi

	assert_eq "$before" "$(latest_on_origin)"
	assert_not_contains "$(calls)" "gh release delete"
	assert_not_contains "$(calls)" "gh release create"
}

inherited_tag_is_taken_over() {
	built 4.4.0.1
	git push -q origin main:refs/tags/latest
	commit "Fork change" fork.txt
	commit=$(git rev-parse main)

	publish 4.4.0.1 "$commit" release/Onion-v4.4.0.1.zip > /dev/null 2>&1 || fail "publishing failed"

	assert_eq "$commit" "$(latest_on_origin)"
}

wrong_zip_publishes_nothing() {
	built 4.4.0.1
	git push -q origin main:refs/tags/latest
	before=$(latest_on_origin)
	mkdir "$GITHUB/latest"
	commit "Fork change" fork.txt

	if publish 4.4.0.2 "$(git rev-parse main)" release/Onion-v4.4.0.1.zip > /dev/null 2>&1; then
		fail "published a zip of another version"
	fi
	if publish 4.4.0.2 "$(git rev-parse main)" release/Onion-v4.4.0.2.zip > /dev/null 2>&1; then
		fail "published a zip that does not exist"
	fi

	assert_eq "$before" "$(latest_on_origin)"
	assert_eq "" "$(calls)"
}

it "the first Candidate puts latest on its commit and attaches its zip to a prerelease" first_candidate_is_published
it "a later Candidate replaces the one under latest" later_candidate_replaces_the_one_under_latest
it "the Candidate under latest keeps its release when the tag cannot be moved" candidate_keeps_its_release_when_the_tag_cannot_move
it "a latest tag with no release, as inherited from Upstream, is taken over" inherited_tag_is_taken_over
it "nothing is published when the zip is not the build of that version" wrong_zip_publishes_nothing

finish
