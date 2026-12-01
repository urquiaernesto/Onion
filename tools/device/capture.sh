#!/bin/bash
# The one command that takes the Reference captures only the device can
# give: it runs every capture script on the Miyoo Mini Plus over ssh, through
# tools/device/harness.sh, and stores what each one captured next to it.
# Run it on the development machine; docs/device-captures.md says what the
# device needs first.
#
#   PARITY_DEVICE=root@<address> tools/device/capture.sh [<program>[/<case>]...]
#
# With no argument it runs every capture script of every program. A program
# keeps its capture scripts and their captures in one folder:
#
#   ports/<program>/parity/device/       once the Port exists
#   device-captures/<program>/           until then; the Port moves it
#
#   cases/<case>.sh            the capture script, written from the C
#   data/                      its test data
#   reference/<case>/          what it captured: <frame>.png, run.txt,
#                              input/state.txt, input/manifest.txt, and
#                              stdout, stderr, status, files/ when it has them
#   inputs/<md5>               the content of every file a manifest names
#
# A case that fails or is skipped leaves its earlier capture as it was, so
# the command can be run again, whole or for one case, at any time. The raw
# dumps and the runs that failed stay in target/device-captures/.
#
# CAPTURE_SSH, CAPTURE_FRAMES, CAPTURE_REMOTE and CAPTURE_REPO replace the
# ssh command, the frames tool, the harness's folder on the device and the
# repo, for the tests.

set -euo pipefail

repo=${CAPTURE_REPO:-$(cd "$(dirname "$0")/../.." && pwd)}
remote=${CAPTURE_REMOTE:-/tmp/onion-capture}
device=${PARITY_DEVICE:-}
ssh_command=${CAPTURE_SSH:-ssh}
scratch=$repo/target/device-captures

say() {
	printf '%s\n' "$*"
}

die() {
	printf 'capture: %s\n' "$*" >&2
	exit 2
}

on_device() {
	$ssh_command -o BatchMode=yes -o ConnectTimeout=10 "$device" "$@"
}

[ -n "$device" ] || die "PARITY_DEVICE names the device, as ssh does: root@<address>. See docs/device-captures.md."

# Every program with capture scripts, as "<program> <folder>" lines.
programs() {
	local folder
	for folder in "$repo"/ports/*/parity/device "$repo"/device-captures/*; do
		[ -d "$folder/cases" ] || continue
		case $folder in
			*/parity/device) echo "$(basename "$(dirname "$(dirname "$folder")")") $folder" ;;
			*) echo "$(basename "$folder") $folder" ;;
		esac
	done
}

folder_of() {
	programs | awk -v p="$1" '$1 == p { print $2 }'
}

# The cases to run, as "<program> <case>" lines.
selected=()
if [ $# -eq 0 ]; then
	while read -r program folder; do
		for script in "$folder"/cases/*.sh; do
			[ -e "$script" ] && selected+=("$program $(basename "$script" .sh)")
		done
	done < <(programs)
else
	for wanted in "$@"; do
		program=${wanted%%/*}
		folder=$(folder_of "$program")
		[ -n "$folder" ] || die "no capture scripts for $program"
		if [ "$wanted" != "$program" ]; then
			[ -f "$folder/cases/${wanted#*/}.sh" ] || die "no capture script $wanted"
			selected+=("$program ${wanted#*/}")
		else
			for script in "$folder"/cases/*.sh; do
				[ -e "$script" ] && selected+=("$program $(basename "$script" .sh)")
			done
		fi
	done
fi
[ ${#selected[@]} -gt 0 ] || die "no capture script to run"

# Every script is read before the device is touched.
for entry in "${selected[@]}"; do
	read -r program case_name <<< "$entry"
	out=$(sh "$repo/tools/device/harness.sh" check "$(folder_of "$program")/cases/$case_name.sh" 2>&1) ||
		die "$program/$case_name does not pass its check: $out"
done

if [ -n "${CAPTURE_FRAMES:-}" ]; then
	frames=$CAPTURE_FRAMES
else
	say "Building the frames tool..."
	(cd "$repo" && cargo build --release --quiet -p frames) || die "cannot build the frames tool"
	frames=$repo/target/release/frames
fi

say "Reaching $device..."
on_device true || die "cannot reach $device over ssh: is the device on the same network, with SSH enabled in Tweaks? See docs/device-captures.md."

# The kit: the harness and the folders of the selected programs, without
# their captures.
say "Copying the harness and the scripts to the device..."
kit_paths=(tools/device/harness.sh)
for program in $(printf '%s\n' "${selected[@]}" | cut -d' ' -f1 | sort -u); do
	folder=$(folder_of "$program")
	kit_paths+=("${folder#"$repo"/}/cases")
	[ ! -d "$folder/data" ] || kit_paths+=("${folder#"$repo"/}/data")
done
(cd "$repo" && COPYFILE_DISABLE=1 tar -c --format ustar -f - "${kit_paths[@]}") |
	on_device "rm -rf $remote/kit && mkdir -p $remote/kit && tar -x -C $remote/kit -f -" ||
	die "cannot copy the harness to the device"

preflight=$(on_device "sh $remote/kit/tools/device/harness.sh preflight") ||
	die "the preflight failed on the device: $preflight"
say "$preflight" | sed 's/^/  /'
case $preflight in
	*"MainUI NOT running"*) die "MainUI is not running: leave the device at its main menu" ;;
esac

# convert <staged case>: every dump to a PNG, by the geometry run.txt gives.
convert() {
	local staged=$1 line frame width height stride
	grep -E '^[0-9.]+ grab [^ ]+ width=' "$staged/run.txt" | while read -r line; do
		set -- $line
		frame=$3
		width=${4#width=}
		height=${5#height=}
		stride=${6#stride=}
		gzip -dc "$staged/$frame.fb.gz" > "$staged/$frame.raw"
		"$frames" png --width "$width" --height "$height" --stride "$stride" "$staged/$frame.raw" "$staged/$frame.png"
		rm "$staged/$frame.raw"
	done
}

started=$SECONDS
captured=0
skipped=0
failed=()
for entry in "${selected[@]}"; do
	read -r program case_name <<< "$entry"
	folder=$(folder_of "$program")
	relative=${folder#"$repo"/}
	staged=$scratch/$program/$case_name
	say "$program/$case_name"

	# The machine already has these files; the device does not send them.
	mkdir -p "$folder/inputs"
	ls "$folder/inputs" | on_device "cat > $remote/known"

	status=0
	on_device "sh $remote/kit/tools/device/harness.sh run $remote/kit/$relative/cases/$case_name.sh $remote/out" || status=$?
	rm -rf "$staged"
	mkdir -p "$staged"
	on_device "tar -c -C $remote/out -f - . && rm -rf $remote/out" | tar -x -C "$staged" -f - ||
		{ failed+=("$program/$case_name: nothing came back"); continue; }

	if [ "$status" -ne 0 ]; then
		failed+=("$program/$case_name: $(sed -n 's/^[0-9.]* failed: //p' "$staged/run.txt" 2> /dev/null | tail -n 1)")
		say "  FAILED, its run is in ${staged#"$repo"/}"
		continue
	fi
	if [ -e "$staged/skipped" ]; then
		skipped=$((skipped + 1))
		say "  $(cat "$staged/skipped")"
		continue
	fi
	convert "$staged" || {
		failed+=("$program/$case_name: a frame could not be converted")
		continue
	}
	if [ -d "$staged/blobs" ]; then
		mv "$staged"/blobs/* "$folder/inputs/" 2> /dev/null || true
		rmdir "$staged/blobs"
	fi
	rm -rf "$folder/reference/$case_name"
	mkdir -p "$folder/reference/$case_name"
	(cd "$staged" && find . ! -name '*.fb.gz' ! -name . -prune -exec cp -R {} "$folder/reference/$case_name/" \;)
	captured=$((captured + 1))
	say "  captured: $(find "$folder/reference/$case_name" -maxdepth 1 -name '*.png' | wc -l | tr -d ' ') frames"
done

elapsed=$((SECONDS - started))
say ""
say "Captured $captured, skipped $skipped, failed ${#failed[@]} of ${#selected[@]} in $((elapsed / 60)) min $((elapsed % 60)) s."
for failure in "${failed[@]+"${failed[@]}"}"; do
	say "  failed: $failure"
done
[ ${#failed[@]} -eq 0 ]
