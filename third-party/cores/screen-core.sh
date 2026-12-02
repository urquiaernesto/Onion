#!/bin/bash
# Pre-screen of a Core's variants under qemu-arm, before any goes to the device.
#
#   screen-core.sh <core> <content> [--frames <n>] [--state <file>]
#                  [--system <dir>] [--option <key>=<value>]...
#   screen-core.sh --verdict <csv>
#
# The variants are A, the file Onion ships, and every build/out/<core>/<X>/
# that build-core.sh made, where X is one capital letter. Each runs in
# miniretro for <n> frames (default 600), from the start of <content> or from
# <state>, a savestate made with A at the scene to screen. The Core options
# are Onion's (static/configs/Saves/CurrentProfile/config/), then --option.
#
# Per variant, build/screen/<core>/<content>[@<state>]/ gets the frames
# (one every 60), the audio (Ogg Vorbis, as miniretro encodes it), the logs
# and a row of screen.csv:
#   exit          miniretro's exit status; 124 is a run stopped after
#                 SCREEN_TIMEOUT seconds (default 900)
#   state_from_A  whether it loaded A's savestate: <state> when given,
#                 otherwise the one A dumped halfway through its run
#   peak_rss_kb   qemu-arm's peak resident memory, read on the host: qemu-user
#                 does not fake the guest's /proc/self/status
#   wall_s        wall time under qemu: not a measure of speed on the device
#   insns         guest instructions executed, from QEMU's libinsn plugin
#   frames_sha, audio_sha  hashes of the frames and of the decoded audio;
#                 audio_sha is `unreadable` when a stopped run cut the file
#   checks        ok when build/out/.../checks.txt has no FAIL
# then the verdict (see verdict below). The hashes and the instruction count
# are hints for a human to read, never a ranking.
#
# <content>, <state> and <dir> must be under the home directory, which is
# what colima mounts.
#
# For tests/screen-faults.sh, two variables replace what is screened:
# CORES_BUILD the build tree (default build/ next to this script), and
# SCREEN_A the Core that stands for A (default the file Onion ships). Both
# must be under the home directory too.

set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)

# verdict <csv>: prints the CSV with a verdict column added. A, the shipped
# file, is the baseline; when A itself fails, no variant is judged. A variant
# is vetoed when it hung (stopped by SCREEN_TIMEOUT, exit 124), crashed,
# failed check-core.sh, or peaked more than max(8 MB, 10 %) above A's memory.
# A crash or a hang is named first: without --state, the savestate test is a
# second run that crashes or hangs too. Refusing A's savestate is no veto
# (#104): the winner ships with a line in the release notes. With --state
# miniretro then stops (255), so the scene was never run: the variant needs a
# savestate of its own.
verdict() {
	awk -F , -v OFS=, '
		function problem(exit_status, state) {
			if (exit_status == 124) return "hung (stopped by SCREEN_TIMEOUT)"
			if (exit_status != 0 && exit_status != 255) return "crashed (exit " exit_status ")"
			if (exit_status == 255 && state == "ok") return "crashed (exit 255)"
			return ""
		}
		NR == 1 { print $0, "verdict"; next }
		$1 == "A" {
			base = $4
			a_failed = problem($2, $3)
			if (a_failed == "" && $3 != "ok") a_failed = "refused the savestate"
			print $0, (a_failed == "" ? "baseline" : "baseline failed: " a_failed)
			next
		}
		a_failed != "" { print $0, "no verdict: A failed"; next }
		problem($2, $3) != "" { print $0, "veto: " problem($2, $3); next }
		$9 != "ok" { print $0, "veto: failed check-core.sh"; next }
		$4 > base + (base / 10 > 8192 ? base / 10 : 8192) {
			print $0, "veto: peak memory " $4 " kB against " base " kB for A"; next
		}
		$3 != "ok" && $2 == 255 { print $0, "not screened: refused A\047s savestate; screen it from its own"; next }
		$3 != "ok" { print $0, "pass; release note: refused A\047s savestate"; next }
		{ print $0, "pass" }' "$1"
}

if [ "${1:-}" = --verdict ]; then
	verdict "$2"
	exit
fi

usage() {
	sed -n '4,6p' "$0" >&2
	exit 2
}

absolute() {
	(cd "$(dirname "$1")" && echo "$(pwd)/$(basename "$1")")
}

if [ "${1:-}" != --inside ]; then
	[ $# -ge 2 ] || usage
	core=$1 content=$(absolute "$2")
	shift 2
	build=${CORES_BUILD:-$here/build}
	mkdir -p "$build"
	mounts=(-v "$root":/onion:ro -v "$build":/build -v "$(dirname "$content")":/content:ro)
	args=("$core" "/content/$(basename "$content")")
	if [ -n "${SCREEN_A:-}" ]; then
		a=$(absolute "$SCREEN_A")
		mounts+=(-v "$(dirname "$a")":/baseline:ro)
		args+=(--a "/baseline/$(basename "$a")")
	fi
	while [ $# -gt 0 ]; do
		case $1 in
			--frames | --option) args+=("$1" "$2") ;;
			--state)
				state=$(absolute "$2")
				mounts+=(-v "$(dirname "$state")":/state:ro)
				args+=(--state "/state/$(basename "$state")")
				;;
			--system)
				mounts+=(-v "$(absolute "$2")":/system:ro)
				args+=(--system /system)
				;;
			*) usage ;;
		esac
		shift 2
	done
	image=onion-cores-screen:$(cd "$here" && { shasum -a 256 Dockerfile 2> /dev/null || sha256sum Dockerfile; } | cut -c1-16)
	docker image inspect "$image" > /dev/null 2>&1 ||
		docker build --platform linux/arm64 --target screen -t "$image" "$here"
	exec docker run --rm --platform linux/arm64 -e SCREEN_TIMEOUT "${mounts[@]}" \
		-v "$here/screen-core.sh":/screen-core.sh:ro "$image" /screen-core.sh --inside "${args[@]}"
fi

# Inside the image from here on.
shift
core=$1 content=$2
shift 2
frames=600 state='' system=/tmp/system options=()
baseline=/onion/static/build/RetroArch/.retroarch/cores/${core}_libretro.so
while [ $# -gt 0 ]; do
	case $1 in
		--a) baseline=$2 ;;
		--frames) frames=$2 ;;
		--state) state=$2 ;;
		--system) system=$2 ;;
		--option) options+=("$2") ;;
	esac
	shift 2
done
mkdir -p "$system"

# Onion's own Core options, as the device would run them.
optfile=$(find /onion/static/configs/Saves/CurrentProfile/config -iname "${core}.opt" | head -1)
envvars=()
if [ -n "$optfile" ]; then
	while IFS= read -r line; do envvars+=("$line"); done < <(sed -n 's/^\([^ ]*\) = "\(.*\)"$/\1=\2/p' "$optfile")
fi
envvars+=(${options[@]+"${options[@]}"})

# RetroArch writes a savestate compressed (rzip) and wrapped in a RASTATE
# header; miniretro hands the file to the Core as it is. This keeps the
# Core's own data, the MEM block.
raw_state() {
	python3 - "$1" "$2" << 'PY'
import struct, sys, zlib
def unpack(data):
    if data[:8] == b'#RZIPv\x01#':
        out, pos = b'', 20
        while pos < len(data):
            size, = struct.unpack_from('<I', data, pos)
            out += zlib.decompress(data[pos + 4:pos + 4 + size])
            pos += 4 + size
        data = out
    if data[:8] == b'RASTATE\x01':
        pos = 8
        while pos < len(data):
            ident, size = data[pos:pos + 4], struct.unpack_from('<I', data, pos + 4)[0]
            if ident == b'MEM ':
                return data[pos + 8:pos + 8 + size]
            pos += 8 + ((size + 7) & ~7)
        raise ValueError('no MEM block')
    return data
try:
    data = unpack(open(sys.argv[1], 'rb').read())
except (OSError, ValueError, struct.error, zlib.error) as error:
    sys.exit('screen-core.sh: cannot read the savestate %s: %s' % (sys.argv[1], error))
open(sys.argv[2], 'wb').write(data)
PY
}

name=$(basename "$content")${state:+@$(basename "$state")}
if [ -n "$state" ]; then
	raw_state "$state" /tmp/state.raw
	state=/tmp/state.raw
fi
out=/build/screen/$core/$name
rm -rf "$out"
mkdir -p "$out"

variants=(A)
for dir in /build/out/"$core"/[A-Z]; do
	[ -f "$dir/${core}_libretro.so" ] && variants+=("$(basename "$dir")")
done

library() {
	if [ "$1" = A ]; then
		echo "$baseline"
	else
		echo "/build/out/$core/$1/${core}_libretro.so"
	fi
}

# run <log> <core> <output dir> <qemu option>... -- <miniretro option>...:
# one bounded run of miniretro on the content. Prints its exit status;
# <log>.time gets qemu's peak memory in kB and the wall time in seconds.
# run_frames, when set, replaces the number of frames for this run.
# miniretro's parser wants its required arguments first and --envvar last.
run() {
	local log=$1 so=$2 dir=$3 qemu=()
	shift 3
	while [ "$1" != -- ]; do
		qemu+=("$1")
		shift
	done
	shift
	set +e
	timeout "${SCREEN_TIMEOUT:-900}" /usr/bin/time -f '%M %e' -o "$log.time" \
		qemu-arm ${qemu[@]+"${qemu[@]}"} -L /usr/arm-linux-gnueabihf /usr/local/bin/miniretro \
		-c "$so" -r "$content" -o "$dir" -s "$system" -f "${run_frames:-$frames}" -t 600 "$@" \
		--envvar ${envvars[@]+"${envvars[@]}"} > "$log" 2>&1
	echo $?
	set -e
}

# A dumps the savestate the others load when no <state> is given.
half=$((frames / 2))
echo 'variant,exit,state_from_A,peak_rss_kb,wall_s,insns,frames_sha,audio_sha,checks' > "$out/raw.csv"
for variant in "${variants[@]}"; do
	dir=$out/$variant
	mkdir -p "$dir/frames"
	so=$(library "$variant")
	load=()
	[ -z "$state" ] || load=(--load-savestate "$state")
	dumps=()
	[ "$variant" != A ] || dumps=(--dump-savestates-every "$half")

	# The measured run: frames, audio, peak memory.
	status=$(run "$dir/run.log" "$so" "$dir/frames" -- --dump-frames-every 60 \
		--dump-audio "$dir/audio.ogg" ${load[@]+"${load[@]}"} ${dumps[@]+"${dumps[@]}"})
	if [ "$variant" = A ] && [ -z "$state" ]; then
		mv "$dir/frames/state$(printf %06u "$half").bin" "$out/A-state.bin" 2> /dev/null || true
		rm -f "$dir"/frames/state*.bin
	fi
	rss=0 wall=0
	[ ! -s "$dir/run.log.time" ] || read -r rss wall < <(tail -1 "$dir/run.log.time")

	# The instruction count.
	run "$dir/insns.log" "$so" /tmp -plugin /usr/local/lib/libinsn.so -d plugin -- \
		${load[@]+"${load[@]}"} > /dev/null
	insns=$(sed -n 's/^total insns: //p' "$dir/insns.log")

	# The savestate made with A.
	if [ -n "$state" ]; then
		grep -q 'Failed to load savestate' "$dir/run.log" && from_a=fail || from_a=ok
	elif [ "$variant" = A ]; then
		from_a=ok
	else
		loaded=$(run_frames=120 run "$dir/state.log" "$so" /tmp -- --load-savestate "$out/A-state.bin")
		[ "$loaded" = 0 ] && from_a=ok || from_a=fail
	fi

	frames_sha=- audio_sha=-
	! ls "$dir"/frames/*.png > /dev/null 2>&1 || frames_sha=$(cat "$dir"/frames/*.png | sha256sum | cut -c1-16)
	# The decoded samples: the Ogg container carries a random stream serial.
	# A run that was stopped or crashed can leave the file cut short, which
	# ffmpeg cannot decode: that is recorded, not a reason to stop the screen.
	if [ -s "$dir/audio.ogg" ]; then
		if ffmpeg -nostdin -loglevel error -y -i "$dir/audio.ogg" -f s16le "$dir/audio.raw" 2> "$dir/audio.log"; then
			audio_sha=$(sha256sum < "$dir/audio.raw" | cut -c1-16)
		else
			audio_sha=unreadable
		fi
		rm -f "$dir/audio.raw"
	fi
	if [ "$variant" = A ]; then
		checks=-
	elif grep -q '^FAIL' "/build/out/$core/$variant/checks.txt" 2> /dev/null ||
		[ ! -f "/build/out/$core/$variant/checks.txt" ]; then
		checks=fail
	else
		checks=ok
	fi
	echo "$variant,$status,$from_a,$rss,$wall,${insns:-?},$frames_sha,$audio_sha,$checks" >> "$out/raw.csv"
done

verdict "$out/raw.csv" | tee "$out/screen.csv"
