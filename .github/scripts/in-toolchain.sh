#!/bin/bash
# Runs a command at the repo root inside Upstream's toolchain image.
#
#   in-toolchain.sh [--cross] <command> [<argument>...]
#
# --cross loads the image's cross-compiler environment, which a build for
# the device needs. Without it the command compiles for the machine it runs
# on, as the C test does.
#
# The image is pinned by digest: the one Docker Hub served under the tag
# `latest` on 2026-11-30, built on 2026-01-20.

set -euo pipefail

image=aemiii91/miyoomini-toolchain@sha256:e5123590ad75d27f0f4c91196e3119a255cad45f3ae15243e29a8e0a2ec50132

setup=true
if [ "${1:-}" = --cross ]; then
	setup='source /root/.bashrc'
	shift
fi

[ $# -gt 0 ] || {
	echo "usage: in-toolchain.sh [--cross] <command> [<argument>...]" >&2
	exit 2
}

root=$(cd "$(dirname "$0")/../.." && pwd)

exec docker run --rm -v "$root":/root/workspace "$image" \
	/bin/bash -c "$setup"' && exec "$@"' bash "$@"
