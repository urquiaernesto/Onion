#!/bin/bash
# The capture command, tools/device/capture.sh, from end to end against a
# local stand-in for the device: ssh runs each command here, on the fake
# Miyoo Mini Plus of device-fakes.sh, with the real harness.

. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/device-fakes.sh"

# a_repo: a repo with the harness, the capture command, and one program,
# demo, with one capture script of its own.
a_repo() {
	repo=$sandbox/repo
	mkdir -p "$repo/tools/device" "$repo/device-captures/demo/cases" "$repo/device-captures/demo/data/db"
	cp "$ROOT/tools/device/harness.sh" "$ROOT/tools/device/capture.sh" "$repo/tools/device/"
	echo rows > "$repo/device-captures/demo/data/db/play.sqlite"
	mkdir -p "$root/mnt/SDCARD/Saves/db"
	echo real > "$root/mnt/SDCARD/Saves/db/play.sqlite"
	cat > "$repo/device-captures/demo/cases/menu.sh" <<- 'EOF'
		program demo
		screen_inputs
		use /mnt/SDCARD/Saves/db db
		launch_app Demo
		grab menu
		press RIGHT
		grab next
		quit B
	EOF
	echo "$KEY_B" > "$sandbox/exit-key"
	fake ssh <<- EOF
		#!/bin/bash
		$RECORD
		while [ "\$1" = -o ]; do shift 2; done
		[ ! -e "$sandbox/unreachable" ] || { echo "ssh: connect: no route to host" >&2; exit 255; }
		shift
		export H_ROOT="$root" H_FB="$root/fb" H_FBSYS=/fbsys H_EVENT="$sandbox/event" H_UPTIME="$sandbox/uptime"
		exec sh -c "\$*"
	EOF
	# A frames tool that says what it was asked to convert.
	fake frames <<- 'EOF'
		#!/bin/sh
		echo "$2 $3 $4 $5 $6 $7 $(cat "$8")" > "$9"
	EOF
}

capture() {
	PARITY_DEVICE=root@device CAPTURE_REPO=$repo CAPTURE_SSH=ssh CAPTURE_FRAMES=frames \
		CAPTURE_REMOTE=$root/tmp/onion-capture \
		PATH="$sandbox/bin:$TESTS_DIR/fakes:/usr/bin:/bin:/sbin" bash "$repo/tools/device/capture.sh" "$@"
}

reference=device-captures/demo/reference/menu

every_frame_lands_next_to_its_script_as_a_png() {
	fake_device
	a_repo

	out=$(capture 2>&1) || fail "capture failed: $out"

	assert_eq "--width 2 --height 2 --stride 8 row2row2row3row3" "$(cat "$repo/$reference/menu.png")"
	[ -e "$repo/$reference/next.png" ] || fail "no next.png"
	assert_contains "$(cat "$repo/$reference/run.txt")" "ended on B"
	assert_contains "$out" "Captured 1, skipped 0, failed 0 of 1"
	[ -z "$(find "$repo/device-captures" -name '*.fb.gz')" ] || fail "raw dumps left in the repo"
}

the_input_state_is_stored_with_its_files() {
	fake_device
	a_repo
	md5_of_rows=$(echo rows | md5sum | cut -d' ' -f1)

	capture > /dev/null 2>&1 || fail "capture failed"

	assert_contains "$(cat "$repo/$reference/input/manifest.txt")" "$md5_of_rows 5 /mnt/SDCARD/Saves/db/play.sqlite"
	assert_contains "$(cat "$repo/$reference/input/state.txt")" "model 354"
	assert_eq "rows" "$(cat "$repo/device-captures/demo/inputs/$md5_of_rows")"
	[ ! -e "$repo/$reference/blobs" ] || fail "the blobs stayed in the capture"
}

a_second_run_replaces_the_capture_and_sends_no_file_twice() {
	fake_device
	a_repo
	capture > /dev/null 2>&1 || fail "first capture failed"
	echo stale > "$repo/$reference/stale.png"
	: > "$sandbox/event"

	out=$(capture 2>&1) || fail "second capture failed: $out"

	[ ! -e "$repo/$reference/stale.png" ] || fail "the earlier capture was not replaced"
	[ -e "$repo/$reference/menu.png" ] || fail "no frame"
	[ -z "$(ls "$repo/target/device-captures/demo/menu/blobs" 2> /dev/null)" ] || fail "files were sent again"
}

a_failed_case_keeps_the_earlier_capture() {
	fake_device
	a_repo
	capture > /dev/null 2>&1 || fail "first capture failed"
	touch "$sandbox/deaf"

	out=$(capture 2>&1) && fail "a failed case passed"

	assert_contains "$out" "failed: demo/menu: demo did not end on SIGTERM"
	[ -e "$repo/$reference/menu.png" ] || fail "the earlier capture was lost"
	[ -e "$repo/target/device-captures/demo/menu/run.txt" ] || fail "the failed run was not kept"
}

one_case_can_be_run_alone() {
	fake_device
	a_repo
	cp "$repo/device-captures/demo/cases/menu.sh" "$repo/device-captures/demo/cases/other.sh"

	out=$(capture demo/other 2>&1) || fail "capture failed: $out"

	[ -e "$repo/device-captures/demo/reference/other/menu.png" ] || fail "other was not captured"
	[ ! -e "$repo/$reference" ] || fail "menu was captured too"
}

a_script_that_fails_its_check_stops_everything_before_the_device() {
	fake_device
	a_repo
	echo "press JUMP" >> "$repo/device-captures/demo/cases/menu.sh"

	out=$(capture 2>&1) && fail "capture passed"

	assert_contains "$out" "demo/menu does not pass its check"
	assert_eq "" "$(calls)"
}

an_unreachable_device_is_reported() {
	fake_device
	a_repo
	touch "$sandbox/unreachable"

	out=$(capture 2>&1) && fail "capture passed"

	assert_contains "$out" "cannot reach root@device over ssh"
}

no_device_named_is_reported() {
	a_repo 2> /dev/null

	out=$(PARITY_DEVICE='' CAPTURE_REPO=$repo bash "$repo/tools/device/capture.sh" 2>&1) && fail "capture passed"

	assert_contains "$out" "PARITY_DEVICE names the device"
}

it "stores every frame next to its script, as a PNG" every_frame_lands_next_to_its_script_as_a_png
it "stores the input state with the files it names" the_input_state_is_stored_with_its_files
it "replaces a capture on a second run and sends no file twice" a_second_run_replaces_the_capture_and_sends_no_file_twice
it "keeps the earlier capture when a case fails" a_failed_case_keeps_the_earlier_capture
it "runs one case alone" one_case_can_be_run_alone
it "stops before the device when a script fails its check" a_script_that_fails_its_check_stops_everything_before_the_device
it "says when the device cannot be reached" an_unreachable_device_is_reported
it "says when no device is named" no_device_named_is_reported

finish
