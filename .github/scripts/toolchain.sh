#!/bin/bash
# The derived toolchain image: Upstream's toolchain image plus the pinned
# Rust and qemu-arm, built from the Dockerfile at the repo root.
#
#   toolchain.sh ref      prints the image's name and tag
#   toolchain.sh platform prints the platform the image is for
#   toolchain.sh ensure   makes the image available on this machine
#   toolchain.sh publish  the same, and pushes the image if it had to build it
#
# The tag is a hash of the contents of the Dockerfile and rust-toolchain.toml,
# which are the whole build context, so one tag always names the same image.
# `ensure` uses the image when the machine has it, pulls it when the registry
# has it and builds it otherwise. Only `ci` runs `publish`.
#
# With GHCR_TOKEN set it logs in to the registry first, as GITHUB_ACTOR.

set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
sources="Dockerfile rust-toolchain.toml"
# Upstream's image exists for this platform only.
platform=linux/amd64

sha256() {
	if command -v sha256sum > /dev/null; then sha256sum; else shasum -a 256; fi
}

ref() {
	local hash
	# shellcheck disable=SC2086
	hash=$(cd "$root" && cat $sources | sha256 | cut -c1-16)
	echo "ghcr.io/urquiaernesto/onion-toolchain:$hash"
}

login() {
	[ -n "${GHCR_TOKEN:-}" ] || return 0
	echo "$GHCR_TOKEN" | docker login ghcr.io --username "$GITHUB_ACTOR" --password-stdin
}

# Succeeds without building when the machine or the registry has the image.
available() {
	docker image inspect "$image" > /dev/null 2>&1 ||
		docker pull --platform "$platform" "$image"
}

build() {
	# Plain ustar, without the ._ files and pax headers macOS adds: the legacy
	# docker builder cannot read those.
	# shellcheck disable=SC2086
	COPYFILE_DISABLE=1 tar --format=ustar -C "$root" -c $sources |
		docker build --platform "$platform" --tag "$image" -
}

image=$(ref)

case "${1:-}" in
	ref)
		echo "$image"
		;;
	platform)
		echo "$platform"
		;;
	ensure)
		login
		available || build
		;;
	publish)
		login
		available || {
			build
			docker push "$image"
		}
		;;
	*)
		echo "usage: toolchain.sh ref|platform|ensure|publish" >&2
		exit 2
		;;
esac
