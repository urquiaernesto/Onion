#!/bin/bash
# Integration test of the pre-screen: runs screen-core.sh, for real, under
# qemu-arm in its image, on fake Cores that each fail one way (fake-core.c),
# and checks that every veto fires with the right reason.
#
#   third-party/cores/tests/screen-faults.sh
#
# Needs colima's VM running, as build-core.sh does; not run by ci (the
# images are arm64 and run natively in the VM only). It takes about a minute
# and a half, most of it waiting for the hung Core: SCREEN_TIMEOUT is 10
# seconds here.
# Its files are in build/faults/ (ignored by git), rebuilt from scratch on
# every run. Prints one line per check and exits non-zero when any fails.

set -uo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
work=$here/build/faults
core=picodrive
failed=0

rm -rf "$work"
mkdir -p "$work/so" "$work/content"

# The fakes, compiled for the device in the image build-core.sh uses.
image=onion-cores-build:$(cd "$here" && { shasum -a 256 Dockerfile 2> /dev/null || sha256sum Dockerfile; } | cut -c1-16)
docker image inspect "$image" > /dev/null 2>&1 ||
	docker build --platform linux/arm64 --target build -t "$image" "$here" || exit 1
docker run --rm --platform linux/arm64 -v "$here":/cores "$image" sh -c '
	set -e
	for fault in OK CRASH HANG REFUSE MEMORY; do
		mkdir -p /cores/build/faults/so/$fault
		define=; [ $fault = OK ] || define=-DFAULT_$fault
		arm-linux-gnueabihf-gcc-8 -O2 -shared -fPIC $define /cores/tests/fake-core.c \
			-o /cores/build/faults/so/$fault/'"$core"'_libretro.so
	done' || exit 1

# variant <letter> <fault> [ok|fail]: a built variant, with its checks.txt.
variant() {
	mkdir -p "$work/out/$core/$1"
	cp "$work/so/$2/${core}_libretro.so" "$work/out/$core/$1/"
	if [ "${3:-ok}" = ok ]; then
		echo 'ok - CPU' > "$work/out/$core/$1/checks.txt"
	else
		printf '%s\n' 'ok - CPU' 'FAIL - unit CycloneRun: not defined' > "$work/out/$core/$1/checks.txt"
	fi
}
variant B OK
variant C CRASH
variant D HANG
variant E REFUSE
variant F MEMORY
variant G OK fail

# A content file the fakes ignore.
head -c 32768 /dev/zero > "$work/content/game.md"

# screen [option...]: screen-core.sh on the fakes, A being the given Core
# (default: the one that works). Prints screen.csv.
screen() {
	local a=OK
	if [ "${1:-}" = --a ]; then
		a=$2
		shift 2
	fi
	CORES_BUILD=$work SCREEN_A=$work/so/$a/${core}_libretro.so SCREEN_TIMEOUT=10 \
		"$here/screen-core.sh" "$core" "$work/content/game.md" --frames 60 "$@" > "$work/last.log" 2>&1
	local status=$?
	cat "$work/last.log" >> "$work/all.log"
	return $status
}

# expect <what> <variant> <verdict>: the variant's verdict in the last screen;
# a * in <verdict> stands for any number.
expect() {
	local actual pattern=${3//\*/[0-9]*}
	actual=$(awk -F , -v v="$2" '$1 == v { print $NF }' "$work/last.log")
	# shellcheck disable=SC2053
	if [[ $actual == $pattern ]]; then
		echo "ok - $1"
	else
		echo "not ok - $1"
		echo "    expected: $3"
		echo "    actual:   $actual"
		failed=1
	fi
}

# From the start of the content: the savestate test is a second run, from
# the one A dumped halfway through its own.
screen
expect "A that works is the baseline" A baseline
expect "a Core that works passes" B pass
expect "a crash is a veto, named before the savestate it could not load" C 'veto: crashed (exit 139)'
expect "a hang is stopped by SCREEN_TIMEOUT and is a veto" D 'veto: hung (stopped by SCREEN_TIMEOUT)'
expect "a refused savestate of A is a release note, not a veto" E "pass; release note: refused A's savestate"
expect "80 MB more than A is a veto" F 'veto: peak memory * kB against * kB for A'
expect "a failed checks.txt is a veto" G 'veto: failed check-core.sh'

# From a savestate made with A, as the real content will be screened.
cp "$work/screen/$core/game.md/A-state.bin" "$work/content/game.state"
screen --state "$work/content/game.state"
expect "from A's savestate, a Core that works passes" B pass
expect "from A's savestate, a crash is a veto" C 'veto: crashed (exit 139)'
expect "from A's savestate, a hang is a veto" D 'veto: hung (stopped by SCREEN_TIMEOUT)'
expect "a Core that refuses A's savestate is marked as not screened" E "not screened: refused A's savestate; screen it from its own"

# When A itself fails, no variant is judged against it.
screen --a CRASH
expect "A that crashes is a failed baseline" A 'baseline failed: crashed (exit 139)'
expect "no variant is judged when A failed" B 'no verdict: A failed'

# A savestate that cannot be unpacked stops the run with one clear line.
# An rzip header, then a chunk of 100 bytes that is not zlib.
{ printf '#RZIPv\001#'; head -c 12 /dev/zero; printf 'd\000\000\000'; head -c 100 /dev/zero; } > "$work/content/broken.state"
if screen --state "$work/content/broken.state"; then
	echo "not ok - a savestate that cannot be unpacked stops the screen"
	failed=1
elif grep -q 'screen-core.sh: cannot read the savestate' "$work/last.log" && ! grep -q Traceback "$work/last.log"; then
	echo "ok - a savestate that cannot be unpacked stops the screen with one clear line"
else
	echo "not ok - a savestate that cannot be unpacked stops the screen with one clear line"
	sed 's/^/    /' "$work/last.log"
	failed=1
fi

[ "$failed" -eq 0 ] && echo "# all checks passed" || echo "# some checks FAILED; every run's output is in $work/all.log"
exit "$failed"
