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
# none, or a capture is left without its case. A panic fails its case too,
# wherever in the case it happens and whatever the case does with the
# program's status. A named Port that does not exist fails. A Port with
# neither cases nor captures yet is skipped.
#
# `capture` runs the cases of one Port against the given binary, the C the
# Port replaces, and saves the results as its Reference captures.
#
# Every Port is built to abort on a panic, so a panic is a run of the program
# that dies from SIGABRT, and that is what the harness looks for. To see it,
# the program a case finds on PATH is a script of the harness that runs the
# real one and waits for it. The script hands on its stdin, the signals it is
# sent and the way the program ended, so a case sees the program it would see
# without it, with two limits a shell imposes: SIGKILL and SIGSTOP cannot be
# handed on, and a program that exits with 128 plus the number of a signal is
# taken for one that the signal killed.
#
# One failure does not stop the rest: every case of every Port is run and
# reported, and the harness fails at the end. Anything else that goes wrong
# stops it at once.
#
# Run it through .github/scripts/in-toolchain.sh, which is where qemu-arm is
# and where /tmp is a tmpfs. The C reads directories with 32-bit offsets and
# sees them empty on the image's own filesystem. To take the captures of a
# Port, before its C is deleted:
#
#   .github/scripts/in-toolchain.sh --cross /bin/bash -c \
#     'make -C src/<port> BUILD_DIR=/tmp && tools/parity.sh capture <port> /tmp/<port>'
#
# Once the C is deleted, a case added later still gets its capture from it:
# the C is built from the last commit that has it (the tag `port-base` until a
# Sync changes the program), outside the work tree, and every capture taken
# before has to come out as it was:
#
#   git archive port-base src/<port> src/common include lib > target/c.tar
#   .github/scripts/in-toolchain.sh --cross /bin/bash -c \
#     'mkdir /tmp/c && tar -x -C /tmp/c -f target/c.tar &&
#      make -C /tmp/c/src/<port> BUILD_DIR=/tmp && tools/parity.sh capture <port> /tmp/<port>'
#
# PARITY_PORTS, PARITY_BIN and PARITY_RUNNER replace where the Ports are,
# where their binaries are built and what runs a binary.

set -euo pipefail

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

# as_program <binary>: prints the script a case finds on PATH under the
# program's name. It leaves one line in $run/aborted, the arguments, for
# every run of the program that died from SIGABRT.
as_program() {
	printf '#!/bin/bash\nrunner=%q\nbinary=%q\naborted=%q\n' "$runner" "$1" "$run/aborted"
	cat <<- 'EOF'
		child=
		pending=
		interrupted=

		# The signals a case may send to the program. They are trapped before
		# the program starts, so none can end this script in its place.
		forward() {
			interrupted=1
			if [ -n "$child" ]; then
				kill -s "$1" "$child" 2> /dev/null
			else
				pending="$pending $1"
			fi
		}
		for signal in HUP INT QUIT USR1 USR2 PIPE ALRM TERM CONT; do
			trap "forward $signal" "$signal"
		done

		# In the background, because bash only runs a trap while it waits for
		# a background command. Such a command gets /dev/null as its stdin
		# and SIGINT and SIGQUIT ignored, unless it is told otherwise.
		if { : <&0; } 2> /dev/null; then
			(trap - INT QUIT && exec "$runner" "$binary" "$@") <&0 &
		else
			(trap - INT QUIT && exec "$runner" "$binary" "$@") <&- &
		fi
		child=$!
		for signal in $pending; do
			kill -s "$signal" "$child" 2> /dev/null
		done

		# `wait` also returns when a trap has run, with the program still
		# there.
		while :; do
			interrupted=
			status=0
			wait "$child" || status=$?
			[ -n "$interrupted" ] && kill -0 "$child" 2> /dev/null || break
		done

		# The program died from a signal: so does this script, from the same.
		signal=
		[ "$status" -le 128 ] || signal=$(kill -l "$status" 2> /dev/null) || signal=
		if [ -n "$signal" ]; then
			[ "$signal" != ABRT ] || echo "$*" >> "$aborted"
			ulimit -c 0
			trap - "$signal" 2> /dev/null
			kill -s "$signal" $$
		fi
		exit "$status"
	EOF
}

# run_case <port> <binary> <case file>: leaves what the case printed in
# $run/stdout, its log in $run/stderr, its status in $status and its runs of
# the program that died from SIGABRT in $run/aborted. Every case gets a $run
# of its own, so a program one case leaves running cannot reach the next.
run_case() {
	local port=$1 binary=$2 case_file=$3
	run=$(mktemp -d "$scratch/run.XXXXXX")
	mkdir "$run/path" "$run/work"
	: > "$run/aborted"
	as_program "$binary" > "$run/path/$port"
	chmod +x "$run/path/$port"
	status=0
	(
		cd "$run/work"
		PATH=$run/path:$PATH PARITY_DIR=$ports/$port/parity \
			exec bash "$case_file" > "$run/stdout" 2> "$run/stderr"
	) || status=$?
}

# aborted_runs <port>: the runs of the program in the last case that died
# from SIGABRT, one per line as they were typed.
aborted_runs() {
	sed "s/^/$1 /; s/ \$//" "$run/aborted"
}

# has_files <pattern>...: whether any of the patterns names a file.
has_files() {
	local file
	for file in "$@"; do
		[ ! -e "$file" ] || return 0
	done
	return 1
}

check_port() {
	local port=$1 binary=$built/$1 cases=$ports/$1/parity/cases reference=$ports/$1/parity/reference
	local case_file name capture
	[ -d "$ports/$port" ] || {
		not_ok "$port" "no such Port in $ports"
		return
	}
	has_files "$cases"/*.sh "$reference"/*.stdout "$reference"/*.status || {
		echo "skipped - $port: no cases"
		return
	}
	if has_files "$cases"/*.sh && [ ! -x "$binary" ]; then
		not_ok "$port" "not built: $binary"
		return
	fi
	for case_file in "$cases"/*.sh; do
		[ -e "$case_file" ] || continue
		name=$(basename "$case_file" .sh)
		[ -f "$reference/$name.stdout" ] && [ -f "$reference/$name.status" ] || {
			not_ok "$port: $name" "no Reference capture"
			continue
		}
		run_case "$port" "$binary" "$case_file"
		if [ -s "$run/aborted" ]; then
			not_ok "$port: $name" \
				"a panic: the program died from SIGABRT when run as" \
				"$(aborted_runs "$port")" \
				"$(cat "$run/stderr")"
		elif ! cmp -s "$run/stdout" "$reference/$name.stdout"; then
			not_ok "$port: $name" \
				"$(diff -u "$reference/$name.stdout" "$run/stdout" || true)" \
				"$(cat "$run/stderr")"
		elif [ "$status" != "$(cat "$reference/$name.status")" ]; then
			not_ok "$port: $name" \
				"status $status, the Reference capture has $(cat "$reference/$name.status")" \
				"$(cat "$run/stderr")"
		else
			echo "ok - $port: $name"
		fi
	done
	for capture in "$reference"/*.stdout "$reference"/*.status; do
		[ -e "$capture" ] || continue
		name=$(basename "${capture%.*}")
		# The two files of one capture are reported once.
		[ "${capture##*.}" = stdout ] || [ ! -e "$reference/$name.stdout" ] || continue
		[ -f "$cases/$name.sh" ] ||
			not_ok "$port: $name" "a Reference capture with no case"
	done
}

capture_port() {
	local port=$1 binary=$2 cases=$ports/$1/parity/cases reference=$ports/$1/parity/reference
	local case_file name
	[ -f "$binary" ] && [ -x "$binary" ] || {
		not_ok "$port" "not a program: $binary"
		return
	}
	# A case runs in a directory of its own, where a relative path would
	# name nothing.
	binary=$(cd "$(dirname "$binary")" && pwd)/$(basename "$binary")
	has_files "$cases"/*.sh || {
		not_ok "$port" "no cases in $cases"
		return
	}
	rm -rf "$reference"
	mkdir -p "$reference"
	for case_file in "$cases"/*.sh; do
		name=$(basename "$case_file" .sh)
		run_case "$port" "$binary" "$case_file"
		cp "$run/stdout" "$reference/$name.stdout"
		echo "$status" > "$reference/$name.status"
		echo "captured - $port: $name (status $status)"
		[ ! -s "$run/aborted" ] ||
			not_ok "$port: $name" \
				"the program died from SIGABRT, which a check takes for a panic, when run as" \
				"$(aborted_runs "$port")"
	done
}

case "${1:-}" in
	check)
		shift
		if [ $# -eq 0 ]; then
			for port in "$ports"/*/; do
				[ -d "$port" ] || continue
				check_port "$(basename "$port")"
			done
		else
			for port in "$@"; do
				check_port "$port"
			done
		fi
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
