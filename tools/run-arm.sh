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
#
# Every run is bounded: where docker emulates the image, a program that
# should die from a signal (SIGBUS, SIGSEGV, a division by zero) leaves qemu
# hung instead. After RUN_ARM_TIMEOUT seconds the run is told to end, and
# killed 5 seconds later; it fails, and its stderr says `sending signal`.
# The default, 60, is six times the slowest run seen on the development Mac:
# the tests of onion-system, about 10 seconds, on 2026-12-01.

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

# In the foreground, the program stays in the process group of whoever runs
# it. timeout hands on the signals a case sends (SIGTERM, SIGINT) and dies
# from the signal that killed the program, as the program would.
# shellcheck disable=SC2086
exec timeout --foreground -k 5 -v "${RUN_ARM_TIMEOUT:-60}" \
	qemu-arm -cpu cortex-a7 -L "$sysroot" $base "$@"
