#!/bin/bash
# Runs an ARM binary under qemu the way the device would run it: on a
# Cortex-A7, with the toolchain's sysroot as the root its loader and libc
# come from. It works inside the derived toolchain image only.
#
#   tools/run-arm.sh <binary> [<argument>...]
#
# Cargo runs the tests of the ARM target through it (.cargo/config.toml), and
# the Parity harness runs the Ports through it.
#
# qemu is configured by its flags, never by QEMU_* variables: where docker
# itself emulates the image, those would reach the emulator underneath too.

set -euo pipefail

[ $# -gt 0 ] || {
	echo "usage: run-arm.sh <binary> [<argument>...]" >&2
	exit 2
}

sysroot=/opt/miyoomini-toolchain/arm-linux-gnueabihf/libc

# On a machine that emulates the image (an Apple Silicon Mac) qemu-arm cannot
# place its guest at address zero and fails before the program starts. Asking
# the loader to verify libc shows which machine this is, and there the guest
# gets a base above the first 4 GB.
base=
qemu-arm -L "$sysroot" "$sysroot/lib/ld-linux-armhf.so.3" --verify "$sysroot/lib/libc.so.6" \
	2> /dev/null || base="-B 0x100000000"

# shellcheck disable=SC2086
exec qemu-arm -cpu cortex-a7 -L "$sysroot" $base "$@"
