#!/bin/bash
# Builds one row of cores.tsv for the device, in the image of the Dockerfile
# next to this script, and checks the result with check-core.sh.
#
#   build-core.sh <core> <variant>
#
# The build tree is build/ next to this script (ignored by git):
#   build/src/<core>-<commit>/        the clone, one per commit
#   build/out/<core>/<variant>/       the Core under its original name,
#                                     compile-lines.txt (every compile and link
#                                     line as run), checks.txt, and
#                                     same-as.txt: the other variants whose
#                                     Core is byte-identical, one per line
#
# On the development Mac the image is arm64 and runs natively in colima's VM,
# which must be running (`colima start`; its profile holds 6 CPUs and 8 GB).
# CORES_JOBS sets make's parallelism (default 6, the VM's CPUs).

set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
image=onion-cores-build:$(cd "$here" && { shasum -a 256 Dockerfile 2> /dev/null || sha256sum Dockerfile; } | cut -c1-16)

usage() {
	echo "usage: build-core.sh <core> <variant>" >&2
	exit 2
}

# row <core> <variant>: prints the row's fields, one per line.
row() {
	awk -F '\t' -v core="$1" -v variant="$2" \
		'!/^#/ && $1 == core && $2 == variant { for (i = 1; i <= NF; i++) print $i; found = 1 }
		END { exit !found }' "$here/cores.tsv"
}

# same <core dir> <variant>: records in same-as.txt, on both sides, which
# other variants built a byte-identical Core, and forgets the ones that no
# longer do. Two rows that build the same file measure the same thing: that
# is a note for whoever reads the results, not a failed build.
same() {
	local dir=$1 variant=$2 so name other record
	so=$(find "$dir/$variant" -maxdepth 1 -name '*_libretro.so' | head -1)
	name=$(basename "$so")
	: > "$dir/$variant/same-as.txt"
	for other in "$dir"/[A-Z]; do
		if [ "$other" = "$dir/$variant" ] || [ ! -f "$other/$name" ]; then
			continue
		fi
		record=$other/same-as.txt
		{ grep -vx "$variant" "$record" 2> /dev/null || true; } > "$record.new"
		if cmp -s "$so" "$other/$name"; then
			basename "$other" >> "$dir/$variant/same-as.txt"
			echo "$variant" >> "$record.new"
			echo "note - same file as $(basename "$other")"
		fi
		sort "$record.new" > "$record"
		rm "$record.new"
	done
}

if [ "${1:-}" = --same ]; then
	same "$2" "$3"
	exit 0
fi

if [ "${1:-}" != --inside ]; then
	[ $# -eq 2 ] || usage
	row "$1" "$2" > /dev/null || {
		echo "build-core.sh: no row $1 $2 in cores.tsv" >&2
		exit 1
	}
	docker image inspect "$image" > /dev/null 2>&1 ||
		docker build --platform linux/arm64 --target build -t "$image" "$here"
	exec docker run --rm --platform linux/arm64 -e CORES_JOBS \
		-v "$here":/cores "$image" /cores/build-core.sh --inside "$1" "$2"
fi

# Inside the image from here on.
shift
fields=()
while IFS= read -r field; do fields+=("$field"); done < <(row "$1" "$2")
core=${fields[0]} variant=${fields[1]} repo=${fields[2]} commit=${fields[3]}
makefile=${fields[4]} subdir=${fields[5]} make_args=${fields[6]}
submodules=${fields[7]} flags=${fields[8]} units=${fields[9]}
[ "$make_args" != - ] || make_args=
[ "$flags" != - ] || flags=
[ "$units" != - ] || units=

src=/cores/build/src/$core-${commit:0:8}
out=/cores/build/out/$core/$variant
mkdir -p "$out"

# The tree is mounted from the host, owned by another user than the image's.
git config --global --add safe.directory '*'

if [ ! -d "$src/.git" ]; then
	git clone --quiet "$repo" "$src"
fi
cd "$src"
git checkout --quiet --force "$commit"
git clean --quiet -dffx
if [ "$submodules" = yes ]; then
	git submodule --quiet sync --recursive
	git submodule --quiet update --init --recursive --force
	git submodule --quiet foreach --recursive git clean --quiet -dffx
fi

tools=/usr/bin/arm-linux-gnueabihf
cat > /tmp/gcc << EOF
#!/bin/bash
ONION_CC=$tools-gcc-8 exec /cores/cc-wrapper "\$@"
EOF
cat > /tmp/g++ << EOF
#!/bin/bash
ONION_CC=$tools-g++-8 exec /cores/cc-wrapper "\$@"
EOF
chmod +x /tmp/gcc /tmp/g++

# The device's CPU, forced on every line. The Makefiles put it in CFLAGS
# only, so without this an LTO link generates code for the cross GCC's own
# default target (ARMv7, VFPv3-D16, no NEON) and rejects NEON intrinsics.
cpu='-marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard'

: > "$out/compile-lines.txt"
export ONION_FLAGS="$cpu $flags" ONION_CC_LOG=$out/compile-lines.txt

# The tools go in the environment, not on make's command line: a variable
# given there reaches every sub-make too, and PicoDrive builds its Cyclone
# generator with the host's gcc through a sub-make.
export CC=/tmp/gcc CXX=/tmp/g++ CC_AS=/tmp/gcc LD=/tmp/gcc \
	AR=$tools-gcc-ar-8 STRIP=$tools-strip
# shellcheck disable=SC2086
make -C "$subdir" -f "$makefile" -j "${CORES_JOBS:-6}" $make_args \
	> "$out/make.log" 2>&1 || {
	tail -40 "$out/make.log" >&2
	exit 1
}

built=$(find "$subdir" -maxdepth 1 -name "${core}_libretro.so" -newer "$out/compile-lines.txt")
[ -n "$built" ] || {
	echo "build-core.sh: make made no ${core}_libretro.so" >&2
	exit 1
}
cp "$built" "$out/${core}_libretro.so"
# sed -i cannot make its temporary file on colima's mount of the tree.
sed "s|$src/||g" "$out/compile-lines.txt" > /tmp/lines && cat /tmp/lines > "$out/compile-lines.txt"

# shellcheck disable=SC2086
/cores/check-core.sh "$out/${core}_libretro.so" $units | tee "$out/checks.txt"
same "/cores/build/out/$core" "$variant"
