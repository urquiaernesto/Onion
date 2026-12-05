#!/bin/bash
# The device harness, tools/device/harness.sh, against a fake Miyoo Mini
# Plus (device-fakes.sh). What only the device can show is listed in
# docs/device-captures.md.

. "$(dirname "$0")/lib.sh"

. "$(dirname "$0")/device-fakes.sh"

# a_script <name>: a capture script of the program "demo", read from stdin.
a_script() {
	mkdir -p "$sandbox/demo/cases"
	cat > "$sandbox/demo/cases/$1.sh"
	script=$sandbox/demo/cases/$1.sh
}

# The bytes the harness wrote to the input device, one event per line.
events() {
	od -An -tu1 -v "$sandbox/event" | tr -s ' \n' '  ' | sed 's/^ //' |
		awk '{ for (i = 1; i <= NF; i += 16) { line = ""; for (j = i; j < i + 16; j++) line = line $j " "; print line } }' | sed 's/ $//'
}

# tree_sum <dir>: every file under it and its content, to see that nothing
# changed.
tree_sum() {
	(cd "$1" && find . -type f | LC_ALL=C sort | xargs cat | cksum) 2> /dev/null
}

a_script_that_parses_passes_its_check() {
	fake_device
	a_script pages <<- 'EOF'
		program demo
		screen_inputs
		launch_app Demo
		press RIGHT RIGHT
		grab page3
		quit B
	EOF

	out=$(harness check "$script") || fail "check failed: $out"

	assert_contains "$out" "launch chmod a+x ./launch.sh"
	assert_contains "$out" "press RIGHT"
	assert_contains "$out" "grab page3"
	assert_eq "" "$(calls)"
}

an_unknown_key_fails_the_check() {
	fake_device
	a_script typo <<- 'EOF'
		program demo
		press JUMP
	EOF

	out=$(harness check "$script" 2>&1) && fail "check passed: $out"

	assert_contains "$out" "unknown key: JUMP"
}

a_frame_grabbed_twice_fails_the_check() {
	fake_device
	a_script twice <<- 'EOF'
		grab menu
		grab menu
	EOF

	out=$(harness check "$script" 2>&1) && fail "check passed"

	assert_contains "$out" "grab: menu twice"
}

test_data_that_is_missing_fails_the_check() {
	fake_device
	a_script missing <<- 'EOF'
		use /mnt/SDCARD/Saves/db nowhere
	EOF

	out=$(harness check "$script" 2>&1) && fail "check passed"

	assert_contains "$out" "no test data nowhere"
}

every_capture_script_in_the_repo_passes_its_check() {
	fake_device
	local script count=0
	for script in "$ROOT"/device-captures/*/cases/*.sh "$ROOT"/ports/*/parity/device/cases/*.sh; do
		[ -e "$script" ] || continue
		count=$((count + 1))
		out=$(harness check "$script" 2>&1) || fail "${script#"$ROOT"/}: $out"
	done
	[ "$count" -gt 0 ] || fail "no capture script found"
}

a_key_press_writes_each_event_with_its_syn_report() {
	fake_device
	a_script keys <<- 'EOF'
		press A
	EOF

	harness run "$script" "$sandbox/out" || fail "run failed: $(cat "$sandbox/out/run.txt")"

	assert_eq "0 0 0 0 0 0 0 0 1 0 $KEY_A 0 1 0 0 0
0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0
0 0 0 0 0 0 0 0 1 0 $KEY_A 0 0 0 0 0
0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0" "$(events)"
}

a_combo_releases_its_keys_in_reverse() {
	fake_device
	a_script combo <<- 'EOF'
		combo MENU VOLUP
	EOF

	harness run "$script" "$sandbox/out" || fail "run failed"

	assert_eq "1 1 115 1 115 0 1 0" "$(events | awk '$9 == 1 { printf "%s%s %s", sep, $11, $13; sep = " " }')"
}

a_program_is_launched_the_way_mainui_launches_an_app() {
	fake_device
	a_script launch <<- 'EOF'
		program demo
		launch_app Demo
		quit B
	EOF
	echo "$KEY_B" > "$sandbox/exit-key"

	harness run "$script" "$sandbox/out" || fail "run failed: $(cat "$sandbox/out/run.txt")"

	assert_eq 'cd "/mnt/SDCARD/App/Demo"; chmod a+x ./launch.sh; LD_PRELOAD=/mnt/SDCARD/miyoo/app/../lib/libpadsp.so   ./launch.sh
echo $? > "/tmp/onion-capture/hold/status"
while [ ! -e "/tmp/onion-capture/hold/released" ]; do sleep 0.2; done' "$(cat "$root/tmp/cmd_to_run.sh")"
	assert_contains "$(calls)" "killall -TERM MainUI"
	assert_contains "$(cat "$sandbox/out/run.txt")" "ended on B"
	assert_not_contains "$(calls)" "kill -TERM"
	[ -e "$root/tmp/onion-capture/hold/released" ] || fail "runtime.sh was never let go"
}

a_grab_saves_the_visible_buffer_with_its_geometry() {
	fake_device
	a_script grab <<- 'EOF'
		grab menu
	EOF

	harness run "$script" "$sandbox/out" || fail "run failed"

	assert_eq "row2row2row3row3" "$(gzip -dc "$sandbox/out/menu.fb.gz")"
	assert_contains "$(cat "$sandbox/out/run.txt")" "grab menu width=2 height=2 stride=8 pan=0,2 battery=87"
}

a_program_deaf_to_its_exit_key_gets_sigterm_and_never_sigkill() {
	fake_device
	a_script stubborn <<- 'EOF'
		program demo
		launch_app Demo
		quit B
	EOF

	harness run "$script" "$sandbox/out" || fail "run failed"

	assert_contains "$(cat "$sandbox/out/run.txt")" "did not end on B"
	assert_contains "$(calls)" "kill -TERM 4242"
	assert_not_contains "$(calls)" "KILL"
	assert_not_contains "$(calls)" "-9"
}

a_program_that_ignores_sigterm_is_left_running_and_reported() {
	fake_device
	touch "$sandbox/deaf"
	a_script deaf <<- 'EOF'
		program demo
		launch_app Demo
		stop
	EOF

	out=$(harness run "$script" "$sandbox/out" 2>&1) && fail "run passed"

	assert_contains "$out" "demo did not end on SIGTERM; it is left running"
	assert_not_contains "$(calls)" "KILL"
	assert_not_contains "$(calls)" "-9"
}

the_harness_and_its_scripts_never_send_sigkill() {
	local file
	for file in "$HARNESS" "$ROOT"/device-captures/*/cases/*.sh "$ROOT"/tools/device/capture.sh; do
		[ -e "$file" ] || continue
		! grep -nE '\bkill(all)?\b[^#]*(-9\b|-KILL|-SIGKILL|-s +(9|KILL|SIGKILL))' "$file" || fail "SIGKILL in ${file#"$ROOT"/}"
	done
}

protected_paths_are_mounted_over_and_unmounted_in_reverse() {
	fake_device
	a_script protect <<- 'EOF'
		program demo
		protect /mnt/SDCARD/system.json
		protect /mnt/SDCARD/.tmp_update/config
		launch_app Demo
		stop
	EOF

	harness run "$script" "$sandbox/out" || fail "run failed"

	assert_eq "mount -o bind $root/tmp/onion-capture/overlay/1 $root/mnt/SDCARD/system.json
mount -o bind $root/tmp/onion-capture/overlay/2 $root/mnt/SDCARD/.tmp_update/config
killall -TERM MainUI
kill -TERM 4242
umount $root/mnt/SDCARD/.tmp_update/config
umount $root/mnt/SDCARD/system.json" "$(calls | grep -v '^sleep')"
	[ ! -e "$root/tmp/onion-capture/overlay" ] || fail "the copies were left behind"
}

the_mounts_come_before_mainui_ends() {
	fake_device
	a_script order <<- 'EOF'
		program demo
		protect /mnt/SDCARD/system.json
		launch_app Demo
		stop
	EOF

	harness run "$script" "$sandbox/out" || fail "run failed"

	assert_eq "mount killall" "$(calls | grep -E '^(mount|killall)' | cut -d' ' -f1 | tr '\n' ' ' | sed 's/ $//')"
}

the_harness_writes_nothing_to_the_device_data() {
	fake_device
	mkdir -p "$sandbox/demo/data/db"
	echo test rows > "$sandbox/demo/data/db/play.sqlite"
	mkdir -p "$root/mnt/SDCARD/Saves/db"
	echo real rows > "$root/mnt/SDCARD/Saves/db/play.sqlite"
	a_script everything <<- 'EOF'
		program demo
		screen_inputs
		use /mnt/SDCARD/Saves/db db
		record /mnt/SDCARD/Themes
		launch_app Demo
		press A B
		grab one
		keep /mnt/SDCARD/Saves/db
		quit B
	EOF
	before=$(tree_sum "$root/mnt")

	harness run "$script" "$sandbox/out" || fail "run failed: $(cat "$sandbox/out/run.txt")"

	assert_eq "$before" "$(tree_sum "$root/mnt")"
}

the_input_state_lists_every_file_read_with_its_content() {
	fake_device
	a_script inputs <<- 'EOF'
		program demo
		screen_inputs
		launch_app Demo
		stop
	EOF
	md5_of_skin=$(echo skin | md5sum | cut -d' ' -f1)
	md5_of_font=$(echo font | md5sum | cut -d' ' -f1)
	md5_of_flag=$(echo flag | md5sum | cut -d' ' -f1)

	harness run "$script" "$sandbox/out" || fail "run failed"

	manifest=$(cat "$sandbox/out/input/manifest.txt")
	assert_contains "$manifest" "$md5_of_flag 5 /mnt/SDCARD/.tmp_update/config/.showRecents"
	assert_contains "$manifest" "$md5_of_skin 5 /mnt/SDCARD/Themes/Plain/skin/background.png"
	assert_contains "$manifest" "$md5_of_font 5 /customer/app/Exo.ttf"
	assert_contains "$manifest" " /mnt/SDCARD/system.json"
	assert_eq "skin" "$(cat "$sandbox/out/blobs/$md5_of_skin")"
	state=$(cat "$sandbox/out/input/state.txt")
	assert_contains "$state" "onion 4.4.0"
	assert_contains "$state" "model 354"
	assert_contains "$state" "battery 87"
	assert_contains "$state" "binary demo $(echo the binary | md5sum | cut -d' ' -f1)"
}

files_the_machine_already_has_are_not_sent_again() {
	fake_device
	a_script known <<- 'EOF'
		program demo
		record /mnt/SDCARD/Themes
		launch_app Demo
		stop
	EOF
	mkdir -p "$root/tmp/onion-capture"
	echo skin | md5sum | cut -d' ' -f1 > "$root/tmp/onion-capture/known"

	harness run "$script" "$sandbox/out" || fail "run failed"

	assert_contains "$(cat "$sandbox/out/input/manifest.txt")" "/mnt/SDCARD/Themes/Plain/skin/background.png"
	[ ! -e "$sandbox/out/blobs" ] || fail "sent again: $(ls "$sandbox/out/blobs")"
}

a_program_run_directly_leaves_its_output_and_status() {
	fake_device
	mkdir -p "$root/work"
	a_script direct <<- 'EOF'
		run /work "echo converted; echo oops >&2; echo out > result.png; exit 3"
		keep /work/result.png
	EOF

	harness run "$script" "$sandbox/out" || fail "run failed"

	assert_eq "converted" "$(cat "$sandbox/out/stdout")"
	assert_eq "oops" "$(cat "$sandbox/out/stderr")"
	assert_eq "3" "$(cat "$sandbox/out/status")"
	assert_eq "out" "$(cat "$sandbox/out/files/work/result.png")"
}

a_script_that_needs_the_charger_is_skipped_without_it() {
	fake_device
	a_script charging <<- 'EOF'
		program demo
		requires charging
		launch_app Demo
	EOF

	harness run "$script" "$sandbox/out" || fail "run failed"

	assert_contains "$(cat "$sandbox/out/skipped")" "not charging"
	assert_not_contains "$(calls)" "killall"
}

an_app_the_device_does_not_have_is_skipped() {
	fake_device
	a_script missing-app <<- 'EOF'
		program demo
		launch_app Other
	EOF

	harness run "$script" "$sandbox/out" || fail "run failed"

	assert_contains "$(cat "$sandbox/out/skipped")" "the app Other is not installed"
	assert_not_contains "$(calls)" "killall"
}

a_daemon_is_restarted_outside_the_overlays_at_the_end() {
	fake_device batmon
	touch "$state/running-batmon"
	a_script daemon <<- 'EOF'
		program batmon
		protect /mnt/SDCARD/system.json
		daemon /mnt/SDCARD/.tmp_update "batmon"
		pause 2
	EOF
	fake batmon <<- EOF
		#!/bin/sh
		$RECORD
		touch "$state/running-batmon"
	EOF

	harness run "$script" "$sandbox/out" || fail "run failed: $(cat "$sandbox/out/run.txt")"
	for _ in 1 2 3 4 5 6 7 8 9 10; do
		[ "$(calls | grep -c '^batmon')" -lt 2 ] || break
		sleep 0.2
	done

	assert_eq "mount killall batmon kill umount batmon" \
		"$(calls | grep -vE '^sleep' | cut -d' ' -f1 | tr '\n' ' ' | sed 's/ $//')"
}

a_program_that_ends_at_once_counts_as_started() {
	fake_device
	a_script quick <<- 'EOF'
		program demo
		launch /mnt/SDCARD/.tmp_update "bootScreen Boot"
		ended
		grab boot
	EOF
	# It ran and ended before the harness looked: runtime.sh left its status.
	fake killall <<- EOF
		#!/bin/sh
		$RECORD
		touch "$state/mainui-down"
		mkdir -p "$root/tmp/onion-capture/hold"
		echo 0 > "$root/tmp/onion-capture/hold/status"
	EOF

	harness run "$script" "$sandbox/out" || fail "run failed: $(cat "$sandbox/out/run.txt")"

	assert_contains "$(cat "$sandbox/out/run.txt")" "status 0"
	[ -e "$sandbox/out/boot.fb.gz" ] || fail "no frame"
}

a_shell_step_runs_in_the_work_folder() {
	fake_device
	a_script message <<- 'EOF'
		shell "echo Preparing > update_msg"
	EOF

	harness run "$script" "$sandbox/out" || fail "run failed"

	assert_eq "Preparing" "$(cat "$root/tmp/onion-capture/update_msg")"
}

a_listed_folder_has_names_and_sizes_without_content() {
	fake_device
	a_script listed <<- 'EOF'
		list /mnt/SDCARD/Themes
	EOF

	harness run "$script" "$sandbox/out" || fail "run failed"

	assert_eq "listed 5 /mnt/SDCARD/Themes/Plain/skin/background.png" "$(cat "$sandbox/out/input/manifest.txt")"
	[ ! -e "$sandbox/out/blobs" ] || fail "content was copied"
}

a_script_for_another_setting_is_skipped() {
	fake_device
	a_script wifi <<- 'EOF'
		requires setting volume 3
	EOF

	harness run "$script" "$sandbox/out" || fail "run failed"
	assert_contains "$(cat "$sandbox/out/skipped")" "volume is not 3"

	a_script wifi <<- 'EOF'
		requires setting volume 7
	EOF
	harness run "$script" "$sandbox/out" || fail "run failed"
	[ ! -e "$sandbox/out/skipped" ] || fail "skipped with the setting it needs"
}

an_interrupted_run_is_cleaned_up_by_the_next_preflight() {
	fake_device
	mkdir -p "$root/tmp/onion-capture/hold"
	printf '/mnt/SDCARD/system.json\n/mnt/SDCARD/.tmp_update/config\n' > "$root/tmp/onion-capture/mounts"

	out=$(harness preflight) || fail "preflight failed"

	assert_contains "$out" "model 354"
	assert_contains "$out" "MainUI running"
	assert_eq "umount $root/mnt/SDCARD/.tmp_update/config
umount $root/mnt/SDCARD/system.json" "$(calls)"
	[ -e "$root/tmp/onion-capture/hold/released" ] || fail "a held runtime.sh was not let go"
}

the_input_state_is_recorded_before_the_first_key() {
	fake_device
	a_script system-program <<- 'EOF'
		program demo
		protect /mnt/SDCARD/system.json
		pause 1
		press VOLUP
	EOF
	# A program already running, as keymon, saves its settings on the key.
	fake sleep <<- EOF
		#!/bin/sh
		[ ! -s "$sandbox/event" ] || echo '{"volume": 8}' > "$root/tmp/onion-capture/overlay/1"
	EOF
	md5_before=$(md5sum < "$root/mnt/SDCARD/system.json" | cut -d' ' -f1)

	harness run "$script" "$sandbox/out" || fail "run failed: $(cat "$sandbox/out/run.txt")"

	assert_contains "$(cat "$sandbox/out/input/manifest.txt")" "$md5_before "
}

an_input_declared_after_the_program_acts_fails_the_check() {
	fake_device
	a_script late <<- 'EOF'
		program demo
		pause 1
		protect /mnt/SDCARD/system.json
	EOF

	out=$(harness check "$script" 2>&1) && fail "check passed: $out"

	assert_contains "$out" "protect after the program started"
}

a_glob_in_requires_no_file_skips_when_anything_matches() {
	fake_device
	touch "$root/mnt/SDCARD/Themes/Retro.zip"
	a_script archives <<- 'EOF'
		requires no-file '/mnt/SDCARD/Themes/*.zip'
	EOF

	harness run "$script" "$sandbox/out" || fail "run failed"
	assert_contains "$(cat "$sandbox/out/skipped")" "Retro.zip"

	rm "$root/mnt/SDCARD/Themes/Retro.zip"
	harness run "$script" "$sandbox/out" || fail "run failed"
	[ ! -e "$sandbox/out/skipped" ] || fail "skipped without an archive"
}

the_theme_switcher_is_never_run_where_it_would_unpack_archives() {
	local case_script
	for case_script in "$ROOT"/device-captures/themeSwitcher/cases/*.sh; do
		fake_device themeSwitcher
		mkdir -p "$root/mnt/SDCARD/App/ThemeSwitcher"
		echo ./themeSwitcher > "$root/mnt/SDCARD/App/ThemeSwitcher/launch.sh"
		touch "$root/mnt/SDCARD/Themes/Retro.7z"
		: > "$CALLS"

		harness run "$case_script" "$sandbox/out" || fail "run failed: $(cat "$sandbox/out/run.txt")"

		[ -e "$sandbox/out/skipped" ] || fail "${case_script#"$ROOT"/} ran with a theme archive on the card"
		assert_not_contains "$(calls)" "killall"
	done
}

the_game_switcher_is_never_left_through_a_resumed_game() {
	local case_script
	for case_script in "$ROOT"/device-captures/gameSwitcher/cases/*.sh; do
		# MENU, and A on the list, resume a game: gameSwitcher rewrites the
		# command runtime.sh runs next and the game starts outside the
		# overlays.
		! grep -nE '^[[:space:]]*(quit|press|hold|combo)\b.*\b(MENU|A)\b' "$case_script" ||
			fail "${case_script#"$ROOT"/} resumes a game"
		# B removes the flag runtime.sh starts gameSwitcher from.
		grep -q "requires no-file /mnt/SDCARD/.tmp_update/.runGameSwitcher" "$case_script" ||
			fail "${case_script#"$ROOT"/} may remove the device's .runGameSwitcher"
	done
}

it "reads a capture script without touching the device" a_script_that_parses_passes_its_check
it "fails the check of a script that presses an unknown key" an_unknown_key_fails_the_check
it "fails the check of a script that grabs one frame twice" a_frame_grabbed_twice_fails_the_check
it "fails the check of a script whose test data is missing" test_data_that_is_missing_fails_the_check
it "passes the check of every capture script in the repo" every_capture_script_in_the_repo_passes_its_check
it "writes a key press as events, each followed by its SYN_REPORT" a_key_press_writes_each_event_with_its_syn_report
it "releases the keys of a combination in reverse" a_combo_releases_its_keys_in_reverse
it "launches a program the way MainUI launches an app" a_program_is_launched_the_way_mainui_launches_an_app
it "grabs the visible buffer of the framebuffer, with its geometry" a_grab_saves_the_visible_buffer_with_its_geometry
it "ends a program deaf to its exit key with SIGTERM, never SIGKILL" a_program_deaf_to_its_exit_key_gets_sigterm_and_never_sigkill
it "leaves a program that ignores SIGTERM running, and fails" a_program_that_ignores_sigterm_is_left_running_and_reported
it "never sends SIGKILL anywhere in its code or its scripts" the_harness_and_its_scripts_never_send_sigkill
it "mounts copies over protected paths and unmounts them in reverse" protected_paths_are_mounted_over_and_unmounted_in_reverse
it "mounts the overlays before MainUI ends" the_mounts_come_before_mainui_ends
it "writes nothing to the device's data" the_harness_writes_nothing_to_the_device_data
it "records every file the program reads, with its content" the_input_state_lists_every_file_read_with_its_content
it "does not send again a file the machine already has" files_the_machine_already_has_are_not_sent_again
it "keeps the output and status of a program run directly" a_program_run_directly_leaves_its_output_and_status
it "skips a script that needs the charger when it is unplugged" a_script_that_needs_the_charger_is_skipped_without_it
it "skips a script whose app the device does not have" an_app_the_device_does_not_have_is_skipped
it "restarts a daemon outside the overlays at the end" a_daemon_is_restarted_outside_the_overlays_at_the_end
it "counts a program that ends at once as started" a_program_that_ends_at_once_counts_as_started
it "runs a shell step in its work folder" a_shell_step_runs_in_the_work_folder
it "lists a folder by names and sizes, without content" a_listed_folder_has_names_and_sizes_without_content
it "skips a script made for another setting" a_script_for_another_setting_is_skipped
it "cleans up an interrupted run at the next preflight" an_interrupted_run_is_cleaned_up_by_the_next_preflight
it "records the input state before the first key reaches the program" the_input_state_is_recorded_before_the_first_key
it "fails the check of a script that declares an input after the program acts" an_input_declared_after_the_program_acts_fails_the_check
it "skips a script when anything matches the pattern of requires no-file" a_glob_in_requires_no_file_skips_when_anything_matches
it "never runs themeSwitcher where it would unpack or delete theme archives" the_theme_switcher_is_never_run_where_it_would_unpack_archives
it "never leaves gameSwitcher through a resumed game" the_game_switcher_is_never_left_through_a_resumed_game

finish
