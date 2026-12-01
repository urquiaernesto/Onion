#!/bin/bash
# Runs a command at the repo root inside the derived toolchain image, which
# toolchain.sh pulls or builds first when this machine lacks it.
#
#   in-toolchain.sh [--cross] <command> [<argument>...]
#
# --cross loads the image's cross-compiler environment, which a build of the
# C for the device needs. Without it the C compiles for the machine it runs
# on, as the C test does. Cargo needs neither: its target is named on its
# command line.
#
# /tmp is a tmpfs inside the container. The Parity checks work there, and the
# C under qemu can only list a directory on a filesystem with small offsets.
#
# RUN_ARM_TIMEOUT, when set, reaches the container: tools/run-arm.sh bounds
# every emulated run with it.

set -euo pipefail

setup=true
if [ "${1:-}" = --cross ]; then
	setup='source /root/.bashrc'
	shift
fi

[ $# -gt 0 ] || {
	echo "usage: in-toolchain.sh [--cross] <command> [<argument>...]" >&2
	exit 2
}

scripts=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$scripts/../.." && pwd)

"$scripts/toolchain.sh" ensure >&2
image=$("$scripts/toolchain.sh" ref)
platform=$("$scripts/toolchain.sh" platform)

exec docker run --rm --platform "$platform" --tmpfs /tmp:exec -e RUN_ARM_TIMEOUT \
	-v "$root":/root/workspace "$image" \
	/bin/bash -c "$setup"' && exec "$@"' bash "$@"
