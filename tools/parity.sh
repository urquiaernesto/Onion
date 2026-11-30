#!/bin/bash
# The Parity harness for the development machine: runs the ARM binary of a
# Port under qemu and compares what it does with the Port's Reference
# captures. `make parity` runs it, the same way locally and in `ci`.
#
#   tools/parity.sh check [<port>...]
#   tools/parity.sh capture <port> <binary>
#
# A Port keeps its cases and their captures next to its code:
#
#   ports/<port>/parity/cases/<case>.sh           what is done to the program
#   ports/<port>/parity/reference/<case>.stdout   what the case printed
#   ports/<port>/parity/reference/<case>.status   and how it ended
#
# A case is a bash script. It starts in an empty directory of its own, with
# the program on PATH under its name and PARITY_DIR naming the Port's parity/
# folder. Everything the case prints and its exit status are what is
# compared: a case shows a file the program wrote by printing it. stderr
# never counts, it is log.
#
# `check` runs every case of every Port (or of the named ones) against the
# built Port and fails when a case differs from its Reference capture, has
# none, or a capture is left without its case. A Port with no cases yet is
# skipped.
#
# `capture` runs the cases of one Port against the given binary, the C the
# Port replaces, and saves the results as its Reference captures.
#
# Run it through .github/scripts/in-toolchain.sh, which is where qemu-arm is
# and where /tmp is a tmpfs. The C reads directories with 32-bit offsets and
# sees them empty on the image's own filesystem. To take the captures of a
# Port, before its C is deleted:
#
#   .github/scripts/in-toolchain.sh --cross /bin/bash -c \
#     'make -C src/<port> BUILD_DIR=/tmp && tools/parity.sh capture <port> /tmp/<port>'
#
# PARITY_PORTS, PARITY_BIN and PARITY_RUNNER replace where the Ports are,
# where their binaries are built and what runs a binary.

set -u

root=$(cd "$(dirname "$0")/.." && pwd)
ports=${PARITY_PORTS:-$root/ports}
built=${PARITY_BIN:-$root/target/armv7-unknown-linux-gnueabihf/release}
runner=${PARITY_RUNNER:-$root/tools/run-arm.sh}

scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT

failed=0

not_ok() {
	failed=1
	echo "not ok - $1"
	shift
	printf '%s\n' "$@" | sed 's/^/    /'
}

# run_case <port> <binary> <case file>: leaves what the case printed in
# $scratch/stdout, its log in $scratch/stderr and its status in $status.
run_case() {
	local port=$1 binary=$2 case_file=$3
	rm -rf "$scratch/path" "$scratch/work"
	mkdir -p "$scratch/path" "$scratch/work"
	printf '#!/bin/sh\nexec "%s" "%s" "$@"\n' "$runner" "$binary" > "$scratch/path/$port"
	chmod +x "$scratch/path/$port"
	(
		cd "$scratch/work" || exit 125
		PATH=$scratch/path:$PATH PARITY_DIR=$ports/$port/parity \
			bash "$case_file" > "$scratch/stdout" 2> "$scratch/stderr"
	)
	status=$?
}

cases_of() {
	ls "$ports/$1/parity/cases"/*.sh 2> /dev/null
}

check_port() {
	local port=$1 binary=$built/$1 reference=$ports/$1/parity/reference
	local case_file name capture
	[ -n "$(cases_of "$port")" ] || {
		echo "skipped - $port: no cases"
		return
	}
	[ -x "$binary" ] || {
		not_ok "$port" "not built: $binary"
		return
	}
	for case_file in $(cases_of "$port"); do
		name=$(basename "$case_file" .sh)
		[ -f "$reference/$name.stdout" ] && [ -f "$reference/$name.status" ] || {
			not_ok "$port: $name" "no Reference capture"
			continue
		}
		run_case "$port" "$binary" "$case_file"
		if ! cmp -s "$scratch/stdout" "$reference/$name.stdout"; then
			not_ok "$port: $name" \
				"$(diff -u "$reference/$name.stdout" "$scratch/stdout")" \
				"$(cat "$scratch/stderr")"
		elif [ "$status" != "$(cat "$reference/$name.status")" ]; then
			not_ok "$port: $name" \
				"status $status, the Reference capture has $(cat "$reference/$name.status")" \
				"$(cat "$scratch/stderr")"
		else
			echo "ok - $port: $name"
		fi
	done
	for capture in "$reference"/*.stdout; do
		[ -e "$capture" ] || continue
		name=$(basename "$capture" .stdout)
		[ -f "$ports/$port/parity/cases/$name.sh" ] ||
			not_ok "$port: $name" "a Reference capture with no case"
	done
}

capture_port() {
	local port=$1 binary=$2 reference=$ports/$1/parity/reference
	local case_file name
	[ -x "$binary" ] || {
		not_ok "$port" "not a program: $binary"
		return
	}
	rm -rf "$reference"
	mkdir -p "$reference"
	for case_file in $(cases_of "$port"); do
		name=$(basename "$case_file" .sh)
		run_case "$port" "$binary" "$case_file"
		cp "$scratch/stdout" "$reference/$name.stdout"
		echo "$status" > "$reference/$name.status"
		echo "captured - $port: $name (status $status)"
	done
}

case "${1:-}" in
	check)
		shift
		# shellcheck disable=SC2046
		[ $# -gt 0 ] || set -- $(ls "$ports")
		for port in "$@"; do
			check_port "$port"
		done
		;;
	capture)
		[ $# -eq 3 ] || {
			echo "usage: parity.sh capture <port> <binary>" >&2
			exit 2
		}
		capture_port "$2" "$3"
		;;
	*)
		echo "usage: parity.sh check [<port>...] | capture <port> <binary>" >&2
		exit 2
		;;
esac

exit "$failed"
