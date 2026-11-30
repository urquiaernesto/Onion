#!/bin/bash
# The derived toolchain image: where it comes from, and who may push it.

. "$(dirname "$0")/lib.sh"

# a_repo: a copy of the script next to a Dockerfile and a rust-toolchain.toml
# of its own, so a test can change what the image is made from.
a_repo() {
	mkdir -p repo/.github/scripts
	cp "$SCRIPTS/toolchain.sh" repo/.github/scripts/
	echo "FROM upstream" > repo/Dockerfile
	echo 'channel = "1.0.0"' > repo/rust-toolchain.toml
}

toolchain() {
	with_fakes repo/.github/scripts/toolchain.sh "$@"
}

# A docker whose machine and registry are two files a test may create:
# $GITHUB/local when the machine already has the image, $GITHUB/registry
# when the registry has it. It lists the build context in $GITHUB/context.
a_docker() {
	fake docker <<EOF
#!/bin/sh
$RECORD
case "\$1 \$2" in
	"image inspect") [ -f "\$GITHUB/local" ] ;;
	"pull "*) [ -f "\$GITHUB/registry" ] ;;
	"build "*) tar -t > "\$GITHUB/context" ;;
esac
EOF
}

image_is_named_after_what_it_is_made_from() {
	a_repo
	local first second
	first=$(toolchain ref)
	echo "$first" | grep -Eq '^ghcr\.io/urquiaernesto/onion-toolchain:[0-9a-f]{16}$' || fail "not a GHCR tag: $first"

	echo "unrelated" > repo/Makefile
	assert_eq "$first" "$(toolchain ref)"

	echo "RUN more" >> repo/Dockerfile
	second=$(toolchain ref)
	[ "$first" != "$second" ] || fail "the Dockerfile changed and the tag did not"

	echo 'channel = "1.0.1"' > repo/rust-toolchain.toml
	[ "$second" != "$(toolchain ref)" ] || fail "rust-toolchain.toml changed and the tag did not"
}

image_is_for_the_platform_of_upstreams() {
	a_repo

	assert_eq "linux/amd64" "$(toolchain platform)"
}

image_already_here_is_left_alone() {
	a_repo
	a_docker
	touch "$GITHUB/local"

	toolchain ensure > /dev/null 2>&1 || fail "ensure failed"

	assert_eq "docker image inspect $(toolchain ref)" "$(calls)"
}

missing_image_is_pulled() {
	a_repo
	a_docker
	touch "$GITHUB/registry"

	toolchain ensure > /dev/null 2>&1 || fail "ensure failed"

	assert_contains "$(calls)" "docker pull --platform linux/amd64 $(toolchain ref)"
	assert_not_contains "$(calls)" "docker build"
}

unpublished_image_is_built_from_the_two_files() {
	a_repo
	a_docker

	toolchain ensure > /dev/null 2>&1 || fail "ensure failed"

	assert_contains "$(calls)" "docker build --platform linux/amd64 --tag $(toolchain ref) -"
	assert_eq "Dockerfile rust-toolchain.toml" "$(sort "$GITHUB/context" | tr '\n' ' ' | sed 's/ $//')"
}

ensure_never_pushes() {
	a_repo
	a_docker

	toolchain ensure > /dev/null 2>&1 || fail "ensure failed"

	assert_not_contains "$(calls)" "docker push"
	assert_not_contains "$(calls)" "docker login"
}

publish_pushes_the_image_it_had_to_build() {
	a_repo
	a_docker

	GHCR_TOKEN=secret GITHUB_ACTOR=driver toolchain publish > /dev/null 2>&1 || fail "publish failed"

	assert_eq "docker login ghcr.io --username driver --password-stdin
docker image inspect $(toolchain ref)
docker pull --platform linux/amd64 $(toolchain ref)
docker build --platform linux/amd64 --tag $(toolchain ref) -
docker push $(toolchain ref)" "$(calls)"
}

publish_leaves_a_published_image_alone() {
	a_repo
	a_docker
	touch "$GITHUB/registry"

	GHCR_TOKEN=secret GITHUB_ACTOR=driver toolchain publish > /dev/null 2>&1 || fail "publish failed"

	assert_not_contains "$(calls)" "docker build"
	assert_not_contains "$(calls)" "docker push"
}

token_is_used_to_pull_too() {
	a_repo
	a_docker
	touch "$GITHUB/registry"

	GHCR_TOKEN=secret GITHUB_ACTOR=driver toolchain ensure > /dev/null 2>&1 || fail "ensure failed"

	assert_eq "docker login ghcr.io --username driver --password-stdin
docker image inspect $(toolchain ref)
docker pull --platform linux/amd64 $(toolchain ref)" "$(calls)"
}

failed_build_fails() {
	a_repo
	fake docker <<EOF
#!/bin/sh
$RECORD
exit 1
EOF
	if toolchain ensure > /dev/null 2>&1; then
		fail "ensure passed without an image"
	fi
}

it "the image is tagged with a hash of the Dockerfile and rust-toolchain.toml, and of nothing else" image_is_named_after_what_it_is_made_from
it "the image is for the one platform Upstream's image exists for" image_is_for_the_platform_of_upstreams
it "an image already on the machine is neither pulled nor built" image_already_here_is_left_alone
it "an image missing from the machine is pulled when the registry has it" missing_image_is_pulled
it "an image the registry lacks is built from the Dockerfile and rust-toolchain.toml alone" unpublished_image_is_built_from_the_two_files
it "making the image available never logs in or pushes" ensure_never_pushes
it "publish pushes the image it had to build" publish_pushes_the_image_it_had_to_build
it "publish does not rebuild or push an image the registry has" publish_leaves_a_published_image_alone
it "a token, when given, is used to log in before pulling" token_is_used_to_pull_too
it "a build that fails leaves the command failed" failed_build_fails

finish
