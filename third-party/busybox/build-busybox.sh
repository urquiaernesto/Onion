#!/bin/bash
# Builds BusyBox, of the version below, for the device, in the image of the
# Dockerfile next to this script, and checks each binary with
# check-busybox.sh.
#
#   build-busybox.sh          the shipped build: the variant O2 alone
#   build-busybox.sh --all    the six variants, for a rerun of
#                             device-busybox.sh, which needs all of them
#   build-busybox.sh --battery [--all]
#                             the compatibility battery alone, on the
#                             variants already built
#
# Once every variant it built passes its checks, the build runs the
# compatibility battery, qemu-busybox.sh, on them: each against the Stock
# firmware's 1.20.2 under qemu-arm, which must be in
# build/stock/busybox-1.20.2 (the device's /bin/busybox, never committed).
# A battery that fails fails the build. Its report is build/qemu/.
#
# O2 is the shipped build because it won on the device: device-busybox.sh's
# run of 2026-12-04 timed the six, and O2 had the least maximum RSS within
# 3 % of the least CPU time (docs/research/busybox-device-2026-12-04/).
#
# The variants differ only in optimisation: -Os, -O2 and -O3, each without
# and with LTO (Os, O2, O3, Os-lto, O2-lto, O3-lto); -O2 and -O3 drop
# BusyBox's size tuning (size-tuning.txt). All of them use the
# configuration busybox.config, the device's CPU flags on every compile and
# link line, and link dynamically against the device's glibc. -Ofast is not
# built.
#
# The build tree is build/ next to this script (ignored by git):
#   build/dl/busybox-<version>.tar.bz2  the tarball, its sha256 verified on
#                                       every run
#   build/src/busybox-<version>/        the source, extracted afresh each run
#   build/obj/<variant>/                the variant's build (make O=)
#   build/out/<variant>/                busybox, compile-lines.txt (every
#                                       compile and link line as run),
#                                       make.log, and checks.txt, only of a
#                                       binary that passed check-busybox.sh
#
# On the development Mac the image is arm64 and runs natively in colima's VM,
# which must be running (`colima start --cpu 6 --memory 8`). BUSYBOX_JOBS sets
# make's parallelism (default 6, the VM's CPUs). Exits non-zero when any
# variant fails to build or to pass its checks.

set -euo pipefail

here=$(dirname "$0")
here=$(cd "$here" && pwd)

version=1.38.0
tarball=busybox-$version.tar.bz2
url=https://busybox.net/downloads/$tarball
# From busybox.net/downloads/busybox-1.38.0.tar.bz2.sha256, published next to
# the tarball. The tarball's detached signature, busybox-1.38.0.tar.bz2.sig,
# was checked on 2026-12-04 against Denys Vlasenko's key
# C9E9416F76E610DBD09D040F47B70C55ACC9965B: good signature.
sha256=34f9ea6ff8636f2c9241153b9114eefa9e65674a45318ae1ef95bb5f31c53bb2
# The build's date, pinned so that two builds of a variant are byte for byte
# the same: kconfig writes it into the banner (`BusyBox v1.38.0 (<date>)`),
# and the banner into the ELF's BuildID. It is the date of the tarball's
# Makefile, 2026-05-13 02:19:59 UTC. SOURCE_DATE_EPOCH is what BusyBox's
# scripts/kconfig/confdata.c reads.
source_date_epoch=1778638799

# The shipped variant, and every variant (--all).
shipped=O2
all='Os O2 O3 Os-lto O2-lto O3-lto'

# plan [--all]: the variants a run builds, the shipped one alone or, with
# --all, all six.
plan() {
	case ${1:-} in
		'') echo "$shipped" ;;
		--all) echo "$all" ;;
		*) return 2 ;;
	esac
}

# The device's CPU, forced on every line by cc-wrapper.
cpu='-marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard'

# dropped <source dir>: the applets of applets-1.20.2.txt that the source
# declares nowhere, one per line, in the list's order. Every applet of
# BusyBox is declared on a line `//applet:IF_X(APPLET...(name, ...))`, where
# the IF_ may nest and the name may be padded with spaces.
dropped() {
	local declared
	# A tree that declares none is no BusyBox: grep's 1 is a failure too.
	declared=$(grep -rh --include='*.[ch]' '^//applet:.*APPLET' "$1") || return 2
	awk '
		NR == FNR {
			line = $0
			while (match(line, /APPLET(_[A-Z]+)?\( *[^ ,()]+/)) {
				name = substr(line, RSTART, RLENGTH)
				sub(/^[^(]*\( */, "", name)
				has[name] = 1
				line = substr(line, RSTART + RLENGTH)
			}
			next
		}
		!/^#/ && !($0 in has)' - "$here/applets-1.20.2.txt" <<< "$declared"
}

# publish <new file> <file>: the file appears whole or not at all. A copy of
# build-core.sh's on integration/cores-1, which has not reached main: the two
# are to become one when it lands.
publish() {
	mv "$1" "$2" || {
		rm -rf "$1" "$2"
		return 2
	}
}

# check <variant dir>: runs check-busybox.sh on the variant, prints its
# lines, and keeps them as checks.txt when the BusyBox passed. The
# checks.txt of an earlier build goes first: a BusyBox that fails a check,
# or checks a tool cut short, is left with none. Called where -e does not
# hold, it stops at each failure itself.
check() {
	local dir=$1 lines status=0
	rm -f "$dir/checks.txt" || return 2
	lines=$("$here/check-busybox.sh" "$dir") || status=$?
	if [ "$status" -eq 0 ]; then
		echo "$lines" > "$dir/checks.txt.new" || return 2
		publish "$dir/checks.txt.new" "$dir/checks.txt" || return 2
	fi
	echo "$lines"
	return "$status"
}

# verdict <variant dir> <status>: the variant's line at the end of a run,
# whose process for it exited with <status>. Only this run's evidence
# counts: its status, and a checks.txt whose every check is ok and whose
# last line says every check ran. A checks.txt that cannot be read, or a
# BusyBox whose size cannot be, gives no verdict.
verdict() {
	local dir=$1 status=$2 name=${1##*/} checks complete size
	if [ "$status" -ne 0 ] || [ ! -e "$dir/checks.txt" ]; then
		echo "$name failed"
		return
	fi
	checks=$(cat "$dir/checks.txt") || return 2
	complete=$(awk '
		{ line[NR] = $0 }
		END {
			whole = NR >= 2 && line[NR] == "end - every check ran"
			for (i = 1; i < NR; i++) if (line[i] !~ /^ok - /) whole = 0
			print whole ? "yes" : "no"
		}' <<< "$checks") || return 2
	if [ "$complete" != yes ]; then
		echo "$name failed"
		return
	fi
	size=$(wc -c < "$dir/busybox") || return 2
	echo "$name $((size)) bytes, passed"
}

case ${1:-} in
	--dropped)
		dropped "$2"
		exit
		;;
	--check)
		check "$2"
		exit
		;;
	--verdict)
		verdict "$2" "$3"
		exit
		;;
	--plan)
		plan "${2:-}"
		exit
		;;
	--inside | --variant) ;;
	'' | --all | --battery)
		docker info > /dev/null 2>&1 || {
			echo "Docker is unreachable: run \`colima start\` (context colima) and run this again" >&2
			exit 1
		}
		image=onion-busybox-build:$(cd "$here" && { shasum -a 256 Dockerfile 2> /dev/null || sha256sum Dockerfile; } | cut -c1-16)
		docker image inspect "$image" > /dev/null 2>&1 ||
			docker build --platform linux/arm64 --target build -t "$image" "$here"
		if [ "${1:-}" = --battery ]; then
			variants=$(plan "${2:-}") || {
				echo "usage: build-busybox.sh --battery [--all]" >&2
				exit 2
			}
			set -- --battery-inside $variants
		else
			set -- --inside "$@"
		fi
		# The battery reads static/, for sh -n.
		exec docker run --rm --platform linux/arm64 -e BUSYBOX_JOBS \
			-v "$here":/busybox -v "$here/../../static":/static:ro \
			"$image" /busybox/build-busybox.sh "$@"
		;;
	--battery-inside)
		shift
		exec "$here/qemu-busybox.sh" "$@"
		;;
	*)
		echo "usage: build-busybox.sh [--all]" >&2
		echo "       build-busybox.sh --battery [--all]" >&2
		exit 2
		;;
esac

# Inside the image from here on.
build=/busybox/build
src=$build/src/busybox-$version
tools=/usr/bin/arm-linux-gnueabihf

# settings <config>: its settings, without kconfig's comments and blank lines.
settings() {
	grep -E '^(CONFIG_|# CONFIG_.* is not set$)' "$1"
}

# variant <name>: builds the variant into build/out/<name>/ and checks it.
# Run as a process of its own (--variant), where -e holds: called from the
# loop below, in a ||, bash would ignore it.
variant() {
	local name=$1 obj=$build/obj/$1 out=$build/out/$1 flags lines status=0
	local wanted got tuning flag
	export SOURCE_DATE_EPOCH=$source_date_epoch
	# An earlier run's checks first: a variant that dies here leaves none.
	rm -f "$out/checks.txt"
	rm -rf "$obj" "$out"
	mkdir -p "$obj" "$out"

	# The configuration must be complete for this version: oldconfig, which
	# asks about every setting it lacks, must find nothing to add or change.
	cp "$here/busybox.config" "$obj/.config"
	make -C "$src" O="$obj" oldconfig < /dev/null > "$out/make.log" 2>&1 || {
		tail -20 "$out/make.log" >&2
		return 1
	}
	# Each by a plain assignment, where -e sees grep fail.
	got=$(settings "$obj/.config")
	wanted=$(settings "$here/busybox.config")
	if [ "$got" != "$wanted" ]; then
		echo "build-busybox.sh: busybox.config is not a full configuration of $version" >&2
		return 1
	fi

	# Os-lto: -Os and -flto. GCC takes the last -O it is given, so the
	# variant's wins over BusyBox's own -Os.
	flags="$cpu -${name%-lto}"
	[ "$name" = "${name%-lto}" ] || flags="$flags -flto"
	# -O2 and -O3 without BusyBox's size tuning, which would cripple them
	# (size-tuning.txt): cc-wrapper removes each flag written !<flag>.
	if [ "${name%-lto}" != Os ]; then
		tuning=$(grep -v '^#' "$here/size-tuning.txt")
		[ -n "$tuning" ] || {
			echo "build-busybox.sh: size-tuning.txt lists no flag" >&2
			return 1
		}
		for flag in $tuning; do
			flags="$flags !$flag"
		done
	fi
	: > "$out/compile-lines.txt"
	# LD is BusyBox's $(CC) -nostdlib: the partial links go through the
	# wrapper too. The applets are archived into lib.a files and linked
	# once, in busybox_unstripped: that link is where LTO generates the code,
	# with the CPU flags of its line. gcc-ar indexes LTO objects, which
	# plain ar cannot.
	ONION_FLAGS=$flags ONION_CC_LOG=$out/compile-lines.txt \
		make -C "$obj" -j "${BUSYBOX_JOBS:-6}" \
		CROSS_COMPILE=arm-linux-gnueabihf- CC=/tmp/gcc AR=$tools-gcc-ar-8 \
		>> "$out/make.log" 2>&1 || {
		tail -40 "$out/make.log" >&2
		return 1
	}
	cp "$obj/busybox" "$out/busybox"
	# sed -i cannot make its temporary file on colima's mount of the tree.
	sed -e "s|$src/||g" -e "s|$obj/||g" "$out/compile-lines.txt" > /tmp/lines
	cat /tmp/lines > "$out/compile-lines.txt"

	lines=$(check "$out") || status=$?
	echo "$lines" | sed "s/^/$name: /"
	return "$status"
}

# A variant, from the loop below.
if [ "$1" = --variant ]; then
	variant "$2"
	exit
fi

# verified <file>: the file matches the tarball's sha256. A mismatch stops the
# build and the file is deleted, so that the next run fetches it again.
verified() {
	echo "$sha256  $1" | sha256sum -c --quiet - || {
		echo "build-busybox.sh: $1 does not match the sha256 of $tarball, $sha256: deleted" >&2
		rm -f "$1"
		exit 1
	}
}

# The tarball, by version, verified by sha256 whether it was just fetched or
# kept from an earlier run. A fetched one is verified before it takes the
# tarball's name.
mkdir -p "$build/dl"
if [ ! -f "$build/dl/$tarball" ]; then
	curl -fsSL -o "$build/dl/$tarball.part" "$url"
	verified "$build/dl/$tarball.part"
	publish "$build/dl/$tarball.part" "$build/dl/$tarball"
fi
verified "$build/dl/$tarball"

rm -rf "$build/src"
mkdir -p "$build/src"
tar -xjf "$build/dl/$tarball" -C "$build/src"

# The list of applets this version dropped is the source's word, kept in the
# repo as dropped.txt: a source that disagrees with it stops the build.
derived=$(dropped "$src")
recorded=$(grep -v '^#' "$here/dropped.txt")
[ "$derived" = "$recorded" ] || {
	echo "build-busybox.sh: the applets of 1.20.2 that $version lacks are not dropped.txt's:" >&2
	diff <(echo "$recorded") <(echo "$derived") >&2 || true
	exit 1
}

cat > /tmp/gcc << EOF
#!/bin/bash
ONION_CC=$tools-gcc-8 exec /busybox/cc-wrapper "\$@"
EOF
chmod +x /tmp/gcc

variants=$(plan "${2:-}")

# Each variant's verdict is taken as soon as its process ends, from that
# process's status: a variant that is not passed fails the run.
failed='' sizes=''
for name in $variants; do
	echo "# $name"
	status=0
	"$0" --variant "$name" || status=$?
	line=$(verdict "$build/out/$name" "$status")
	sizes="$sizes$line
"
	[ "$line" != "$name failed" ] || failed="$failed $name"
done

echo "# sizes"
printf '%s' "$sizes"
[ -z "$failed" ] || {
	echo "build-busybox.sh: failed:$failed" >&2
	exit 1
}

echo "# battery"
# shellcheck disable=SC2086 # one argument per variant
"$here/qemu-busybox.sh" $variants || {
	echo "build-busybox.sh: the compatibility battery failed: build/qemu/" >&2
	exit 1
}
