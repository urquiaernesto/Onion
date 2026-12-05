#!/bin/bash
# How the package puts Onion's BusyBox in front of the Stock firmware's at
# boot (ADR 0006): busybox_links.sh, which links the applets into a folder in
# /tmp, and the start of runtime.sh, which must have that folder first in PATH
# before its first command. Both run on a sandbox: a fake BusyBox in a fake
# Onion bin folder, and a fake Stock firmware bin folder.
#
#   bash third-party/busybox/tests/runtime-links.test.sh
#
# Needs bash and the usual Unix tools only.

. "$(dirname "$0")/lib.sh"

STATIC=$(cd "$RECIPE/../../static/build/.tmp_update" && pwd)
LINKS=$STATIC/script/busybox_links.sh

# sdcard: Onion's bin folder in sd/.tmp_update/bin with a fake BusyBox that
# has the applets sed, awk and wget, and a wget of Onion's own; the script
# folder is the real one. stock/bin is the Stock firmware's, with sed, wget
# and catv, an applet the new build lacks. Each Stock applet that runs writes
# its name to the file ran.
sdcard() {
	local applet
	mkdir -p sd/.tmp_update/bin stock/bin tmp
	ln -s "$STATIC/script" sd/.tmp_update/script
	# As the real one, --install -s <dir> links each applet to the binary's
	# own absolute path (readlink /proc/self/exe); a name already taken is
	# left alone, and so is any other failing link, which gets a line on
	# stderr while the exit status stays 0. --list names every applet.
	cat > sd/.tmp_update/bin/busybox <<'FAKE'
#!/bin/bash
self=$(cd "$(dirname "$0")" && pwd -P)/${0##*/}
case $1 in
	--list) printf '%s\n' sed awk wget ;;
	--install)
		[ "$2" = -s ] || exit 1
		for applet in sed awk wget; do
			ln -s "$self" "$3/$applet" 2> /dev/null
		done
		;;
	*) exit 1 ;;
esac
exit 0
FAKE
	printf '#!/bin/sh\necho onion wget\n' > sd/.tmp_update/bin/wget
	for applet in sed wget catv; do
		printf '#!/bin/sh\necho %s >> "%s/ran"\necho stock %s\n' \
			"$applet" "$sandbox" "$applet" > "stock/bin/$applet"
	done
	chmod +x sd/.tmp_update/bin/* stock/bin/*
}

# install_only <applets> [<stderr line>]: the fake BusyBox's --install links
# only the given applets, prints the line to stderr if there is one, and
# exits 0, as the real one does when some of its links fail.
install_only() {
	cat > sd/.tmp_update/bin/busybox <<FAKE
#!/bin/bash
self=\$(cd "\$(dirname "\$0")" && pwd -P)/\${0##*/}
case \$1 in
	--list) printf '%s\n' sed awk wget ;;
	--install)
		for applet in $1; do
			ln -s "\$self" "\$3/\$applet" 2> /dev/null
		done
		[ -z "${2:-}" ] || echo "${2:-}" >&2
		;;
esac
exit 0
FAKE
}

links() {
	PATH="/usr/bin:/bin" sh "$LINKS" "$sandbox/sd/.tmp_update/bin/busybox" "$sandbox/tmp/applets" \
		"$sandbox/sd/.tmp_update/logs/busybox_links.log"
}

each_applet_is_linked_to_the_busybox_by_its_absolute_path() {
	sdcard
	links || fail "busybox_links.sh failed"
	# mktemp's folder may sit behind a symlink (macOS): compare physical paths.
	local busybox
	busybox=$(pwd -P)/sd/.tmp_update/bin/busybox
	assert_eq "$busybox" "$(readlink tmp/applets/sed)"
	assert_eq "$busybox" "$(readlink tmp/applets/awk)"
}

an_applet_named_like_an_onion_tool_gets_no_link() {
	sdcard
	links || fail "busybox_links.sh failed"
	[ ! -e tmp/applets/wget ] && [ ! -L tmp/applets/wget ] ||
		fail "wget, Onion's own tool, was linked to the BusyBox"
}

# runtime_start <runtime.sh>: its lines up to the fi right after the line
# that puts the links folder first in PATH, the end of its BusyBox block.
# Fails when either is gone.
runtime_start() {
	awk '
		{ print }
		active && /^fi$/ { closed = 1; exit }
		active && !/^[[:space:]]*(#.*)?$/ { exit }
		/^ *export PATH="\$busybox_links:/ { active = 1 }
		END { exit !closed }' "$1"
}

runtime_start "$STATIC/runtime.sh" > /dev/null || {
	echo 'runtime.sh has no line export PATH="$busybox_links:...", closed by a fi'
	exit 1
}

# boot <command> [<runtime.sh>]: runs the start of runtime.sh (the real one,
# or the given copy) with the SD card and /tmp moved into the sandbox, from
# the Stock firmware's PATH, and then the given command in the same shell.
# ash looks a command up once and keeps it, so what that command finds is
# what every later command of runtime.sh finds.
boot() {
	{
		runtime_start "${2:-$STATIC/runtime.sh}" |
			sed -e "s|/mnt/SDCARD|$sandbox/sd|g" -e "s|/tmp/|$sandbox/tmp/|g"
		echo "$1"
	} > boot.sh
	PATH="$sandbox/stock/bin:/usr/bin:/bin" sh boot.sh
}

# A word a plain assignment or the helper's call may have: a quoted string
# with $name or ${name} expansions and nothing that runs a command.
QUOTED='"([^"`$\\]|\$[A-Za-z_{])*"'
ASSIGNMENT='^(export )?[A-Za-z_][A-Za-z0-9_]*=('$QUOTED'|([^][:space:]"`$;&|<>()\\[]|\$[A-Za-z_{])*)$'
CALL_FIRST='^if /bin/sh "\$sysdir/script/busybox_links\.sh"( +'$QUOTED')* *(\\|; then)$'
CALL_MORE='^ *('$QUOTED' *)+(\\|; then)$'
ACTIVATION='^ *export PATH="\$busybox_links:\$PATH"$'
# The loop that drops the links folder from an inherited PATH: only the
# built-in :, case arms whose one command is a plain assignment, and break.
NAME='[A-Za-z_][A-Za-z0-9_]*'
EXPANDED='([^][:space:]"`$;&|<>()\\]|"\$'$NAME'"|\$\{'$NAME'[%#]*[^}`$(]*("\$'$NAME'"[^}`$(]*)*\})*'
LOOP='^ *(while :; do|case \$'$NAME' in|[^`;&|<>()]+\) '$NAME'='$EXPANDED' ;;|\*\) break ;;|esac|done)$'

# order_guard <runtime.sh>: ash keeps the path it first found for a command,
# so a command that ran before the links were in PATH would keep the Stock
# firmware's applet for the rest of runtime.sh. Up to the line that puts the
# links folder first in PATH, runtime.sh may only have comments, blank lines,
# plain assignments (no $(...) or `...`, which would run a command, and
# nothing after them), the call of busybox_links.sh as the condition of an
# if, and that line as the if's only command.
order_guard() {
	local line state=before
	while IFS= read -r line; do
		case $state in
			before)
				if [[ $line =~ $CALL_FIRST ]]; then
					case $line in *'; then') state=body ;; *) state=call ;; esac
					continue
				fi
				case $line in '' | '#'*) continue ;; esac
				[[ $line =~ $ASSIGNMENT ]] && continue
				[[ $line =~ $LOOP ]] && continue
				;;
			call)
				if [[ $line =~ $CALL_MORE ]]; then
					case $line in *'; then') state=body ;; esac
					continue
				fi
				;;
			body)
				[[ $line =~ $ACTIVATION ]] && return 0
				[[ $line =~ ^[[:space:]]*(#.*)?$ ]] && continue
				;;
		esac
		echo "runs a command before the links are first in PATH: $line"
		return 1
	done < "$1"
	echo "never puts the links first in PATH"
	return 1
}

nothing_runs_before_the_links() {
	order_guard "$STATIC/runtime.sh"
}

# The start of runtime.sh runs no Stock applet before the links are first in
# PATH: the fake Stock applets write down that they ran, and the command after
# the BusyBox block writes "activated".
no_stock_applet_runs_before_the_links() {
	sdcard
	boot "echo activated >> '$sandbox/ran'" > /dev/null
	assert_eq "activated" "$(cat ran)"
}

# mutated <sed script>: a copy of runtime.sh with one command slipped in.
mutated() {
	sed "$1" "$STATIC/runtime.sh" > runtime.sh
}

# Regressions: a Stock sed slipped in at each place the boot order could let
# one through, between the call of busybox_links.sh and the line that puts
# the links first in PATH, or after a ; on the assignment before the call.
# Both the guard and a boot catch it.
caught() {
	local why
	why=$(order_guard runtime.sh) && fail "the guard let it through"
	assert_contains "$why" "sed </dev/null"
	sdcard
	boot "echo activated >> '$sandbox/ran'" runtime.sh > /dev/null
	assert_eq "sed
activated" "$(cat ran)"
}

a_command_between_the_call_and_the_path_is_caught() {
	mutated '/^ *export PATH="\$busybox_links:/i\
    sed </dev/null >/dev/null'
	caught
}

a_command_in_the_loop_that_cleans_path_is_caught() {
	mutated 's|^\( *\)\*) break ;;$|\1*) sed </dev/null >/dev/null; break ;;|'
	grep -q 'sed </dev/null >/dev/null; break' runtime.sh || fail "the mutation did not apply"
	caught
}

a_command_after_the_assignment_before_the_call_is_caught() {
	mutated 's|^busybox_links=/tmp/applets$|&; sed </dev/null >/dev/null|'
	caught
}

an_applet_of_the_new_build_comes_from_it_before_the_first_command() {
	sdcard
	assert_eq "$sandbox/tmp/applets/sed" "$(boot 'command -v sed')"
}

an_applet_the_new_build_lacks_comes_from_the_stock_firmware() {
	sdcard
	assert_eq "stock catv" "$(boot catv)"
}

an_onion_tool_still_wins_over_the_applet_of_its_name() {
	sdcard
	assert_eq "onion wget" "$(boot wget)"
}

# The package without its BusyBox (an older SD card's bin folder, say) boots
# as before: every applet from the Stock firmware's, and nothing printed.
a_missing_busybox_leaves_the_stock_firmware_s_applets() {
	sdcard
	rm sd/.tmp_update/bin/busybox
	assert_eq "stock sed" "$(boot sed 2>&1)"
}

# A BusyBox whose --install fails (a full /tmp, say) leaves boot on the
# Stock firmware's applets, and its error in Onion's logs folder, which
# clear_logs does not empty.
a_failing_install_is_logged_and_boot_goes_on() {
	sdcard
	printf '#!/bin/sh\necho "busybox: tmp/applets: No space left on device" >&2\nexit 1\n' \
		> sd/.tmp_update/bin/busybox
	assert_eq "stock sed" "$(boot sed 2>&1)"
	assert_contains "$(cat sd/.tmp_update/logs/busybox_links.log)" \
		"busybox: tmp/applets: No space left on device"
}

# BusyBox's --install goes on past a link it cannot make, prints the error
# and exits 0 (libbb/appletlib.c): a partial install. Boot stays on the
# Stock firmware's applets, and the error is kept in the log.
a_partial_install_is_logged_and_left_out_of_path() {
	sdcard
	install_only sed "busybox: $sandbox/tmp/applets/awk: No space left on device"
	assert_eq "stock sed" "$(boot sed 2>&1)"
	assert_contains "$(cat sd/.tmp_update/logs/busybox_links.log)" \
		"tmp/applets/awk: No space left on device"
}

# The same with nothing on stderr: a link the BusyBox lists but did not make
# is a partial install too.
a_silent_partial_install_is_logged_and_left_out_of_path() {
	sdcard
	install_only sed
	assert_eq "stock sed" "$(boot sed 2>&1)"
	assert_contains "$(cat sd/.tmp_update/logs/busybox_links.log)" "awk"
}

# /tmp is RAM, but runtime.sh may run again without a reboot. A link left
# from an earlier BusyBox (one with catv) must not outlive it: the folder is
# made afresh, and catv comes from the Stock firmware.
a_link_left_from_an_earlier_install_is_gone() {
	sdcard
	mkdir -p tmp/applets
	ln -s "$(pwd -P)/sd/.tmp_update/bin/busybox" tmp/applets/catv
	assert_eq "stock catv" "$(boot catv)"
}

# A boot that installed the links, then one whose install fails, in the same
# /tmp: the second leaves no link of the first in PATH.
a_failing_install_after_a_good_one_leaves_the_stock_firmware_s_applets() {
	sdcard
	assert_eq "$sandbox/tmp/applets/sed" "$(boot 'command -v sed')"
	printf '#!/bin/sh\necho "busybox: broken" >&2\nexit 1\n' > sd/.tmp_update/bin/busybox
	assert_eq "stock sed" "$(boot sed 2>&1)"
}

# A good install after a failed one clears the old log.
a_good_install_clears_the_log_of_a_failed_one() {
	sdcard
	mkdir -p sd/.tmp_update/logs
	echo "busybox --install failed" > sd/.tmp_update/logs/busybox_links.log
	links || fail "busybox_links.sh failed"
	[ ! -e sd/.tmp_update/logs/busybox_links.log ] || fail "the old log was kept"
}

# boot_from <PATH> <command>: boot, from the given PATH instead of the Stock
# firmware's: runtime.sh run again in the same boot, from a shell the last
# run set up.
boot_from() {
	{
		runtime_start "$STATIC/runtime.sh" |
			sed -e "s|/mnt/SDCARD|$sandbox/sd|g" -e "s|/tmp/|$sandbox/tmp/|g"
		echo "$2"
	} > boot.sh
	PATH="$1" sh boot.sh
}

# Regression (#134 re-audit, finding 1): a links folder that is a symlink to
# another folder. The cleanup must not follow it: everything in that folder
# stays, and the links go in a real folder.
a_links_folder_that_is_a_symlink_is_not_followed() {
	sdcard
	mkdir -p keep
	echo precious > keep/file
	ln -s "$(pwd -P)/keep/file" keep/link
	ln -s "$(pwd -P)/keep" tmp/applets
	links || fail "busybox_links.sh failed"
	assert_eq "precious" "$(cat keep/file)"
	[ -L keep/link ] || fail "the link in the symlinked folder was removed"
	[ -L tmp/applets ] && fail "tmp/applets is still a symlink"
	[ -L tmp/applets/sed ] || fail "no link for sed in a real folder"
}

# Regression (#134 re-audit, finding 2): runtime.sh run again from the shell a
# good run set up, its PATH starting with the links folder. An install that
# fails this time leaves the folder out of PATH altogether.
a_rerun_whose_install_fails_drops_the_inherited_links_folder() {
	local activated
	sdcard
	activated=$(boot 'echo "$PATH"')
	assert_contains "$activated" "$sandbox/tmp/applets"
	install_only sed
	assert_eq "stock sed" "$(boot_from "$activated" sed 2>&1)"
	assert_not_contains "$(boot_from "$activated" 'echo "$PATH"')" "$sandbox/tmp/applets"
}

# A good rerun has the links folder in PATH once, not once per run.
a_good_rerun_has_the_links_folder_once_in_path() {
	local path
	sdcard
	path=$(boot 'echo "$PATH"')
	path=$(boot_from "$path" 'echo "$PATH"')
	path=$(boot_from "$path" 'echo "$PATH"')
	assert_eq "1" "$(echo "$path" | tr : '\n' | grep -cx "$sandbox/tmp/applets")"
	assert_eq "$sandbox/tmp/applets" "${path%%:*}"
}

# Regression (#134 third audit, finding 1): a shell a good run set up keeps
# its PATH while runtime.sh runs again and its install links sed only, quietly.
# That shell must find a full set of links or none: the links are made in a
# folder of their own and take the place of the old one only when complete,
# so a failed rerun leaves the old folder as it was, and no other folder.
a_failed_rerun_leaves_a_shell_of_the_good_run_a_full_set_of_links() {
	local activated
	sdcard
	activated=$(boot 'echo "$PATH"')
	install_only sed
	assert_eq "stock sed" "$(boot_from "$activated" sed 2>&1)"
	assert_eq "$sandbox/tmp/applets/sed" "$(PATH=$activated command -v sed)"
	assert_eq "$sandbox/tmp/applets/awk" "$(PATH=$activated command -v awk)"
	assert_eq "applets" "$(ls -A tmp)"
}

# Regression (#134 third audit, finding 2): the shell that runs runtime.sh
# again has the links folder in PATH under another spelling of it, ahead of
# the PATH of a good run, and this time its install links sed only. No
# spelling of the folder survives the cleanup: boot finds the Stock sed.
a_rerun_drops_every_spelling_of_the_inherited_links_folder() {
	local activated spelling
	sdcard
	activated=$(boot 'echo "$PATH"')
	install_only sed
	for spelling in "$sandbox/tmp/applets/" "$sandbox/tmp//applets" \
		"$sandbox/tmp/./applets" "$sandbox/tmp/applets/." "$sandbox//tmp/.//applets//"; do
		assert_eq "stock sed" "$(boot_from "$spelling:$activated" sed 2>&1)"
		assert_eq "/usr/bin/awk" "$(boot_from "$spelling:$activated" 'command -v awk')"
	done
}

# list_fails <status> [<output>]: the fake BusyBox links sed only, quietly,
# and its --list prints the output and exits with the status.
list_fails() {
	cat > sd/.tmp_update/bin/busybox <<FAKE
#!/bin/bash
self=\$(cd "\$(dirname "\$0")" && pwd -P)/\${0##*/}
case \$1 in
	--list) printf '%s' "${2:-}"; exit $1 ;;
	--install) ln -s "\$self" "\$3/sed" ;;
esac
exit 0
FAKE
}

# Regression (#134 re-audit, finding 3): a --list that fails names no
# applet, so nothing would be missing. That is a failed install too.
a_failing_applet_list_is_a_failed_install() {
	sdcard
	list_fails 42
	assert_eq "stock sed" "$(boot sed 2>&1)"
	assert_contains "$(cat sd/.tmp_update/logs/busybox_links.log)" "--list"
}

# The same for a --list that exits 0 and names nothing.
an_empty_applet_list_is_a_failed_install() {
	sdcard
	list_fails 0
	assert_eq "stock sed" "$(boot sed 2>&1)"
	assert_contains "$(cat sd/.tmp_update/logs/busybox_links.log)" "--list"
}

# Regression (#134 re-audit, finding 4): an rm that cannot remove the link of
# wget, Onion's own tool. The folder stays out of PATH, so Onion's wget still
# wins, and the failure is logged.
a_link_that_cannot_go_is_a_failed_install() {
	sdcard
	cat > stock/bin/rm <<'FAKE'
#!/bin/sh
for arg; do
	case $arg in */applets*/wget) exit 1 ;; esac
done
exec /bin/rm "$@"
FAKE
	chmod +x stock/bin/rm
	assert_eq "onion wget" "$(boot wget 2>&1)"
	assert_contains "$(cat sd/.tmp_update/logs/busybox_links.log)" "wget"
	assert_eq "stock sed" "$(boot sed 2>&1)"
}

# Regression (#134 fourth audit): an mv that moves the old links folder aside
# but cannot rename the staging folder to its place. The folder of the
# earlier good run is back at its path, whole, and the failure is logged.
a_failed_publish_puts_the_old_links_folder_back() {
	sdcard
	links || fail "the first busybox_links.sh failed"
	mkdir fakebin
	cat > fakebin/mv <<'FAKE'
#!/bin/sh
case $1 in */applets.new.*) exit 1 ;; esac
exec /bin/mv "$@"
FAKE
	chmod +x fakebin/mv
	! PATH="$sandbox/fakebin:/usr/bin:/bin" sh "$LINKS" "$sandbox/sd/.tmp_update/bin/busybox" \
		"$sandbox/tmp/applets" "$sandbox/sd/.tmp_update/logs/busybox_links.log" ||
		fail "busybox_links.sh succeeded"
	local busybox
	busybox=$(pwd -P)/sd/.tmp_update/bin/busybox
	assert_eq "$busybox" "$(readlink tmp/applets/sed)"
	assert_eq "$busybox" "$(readlink tmp/applets/awk)"
	assert_eq "" "$(ls -d tmp/applets.* 2> /dev/null)"
	assert_contains "$(cat sd/.tmp_update/logs/busybox_links.log)" "could not move"
}

# Every entry of the sandbox outside the links folder, with its contents.
files_outside_the_links() {
	find . -path ./tmp/applets -prune -o -path ./sd/.tmp_update/script -prune \
		-o ! -type d -print | sort | while IFS= read -r file; do
		echo "$file $(cksum < "$file")"
	done
}

nothing_is_written_outside_the_links_folder() {
	local before
	sdcard
	before=$(files_outside_the_links)
	links || fail "busybox_links.sh failed"
	assert_eq "$before" "$(files_outside_the_links)"
}

it "links each applet to the BusyBox by its absolute path" each_applet_is_linked_to_the_busybox_by_its_absolute_path
it "leaves out an applet named like a tool in Onion's bin folder" an_applet_named_like_an_onion_tool_gets_no_link
it "runtime.sh runs no command before the links are first in PATH" nothing_runs_before_the_links
it "runtime.sh runs no Stock applet before the links are first in PATH" no_stock_applet_runs_before_the_links
it "catches a command between the call of busybox_links.sh and PATH" a_command_between_the_call_and_the_path_is_caught
it "catches a command after the assignment before the call" a_command_after_the_assignment_before_the_call_is_caught
it "catches a command in the loop that cleans PATH" a_command_in_the_loop_that_cleans_path_is_caught
it "runtime.sh finds an applet in the new BusyBox before its first command" an_applet_of_the_new_build_comes_from_it_before_the_first_command
it "runtime.sh finds an applet the new build lacks in the Stock firmware" an_applet_the_new_build_lacks_comes_from_the_stock_firmware
it "runtime.sh still finds Onion's own tool over the applet of its name" an_onion_tool_still_wins_over_the_applet_of_its_name
it "runtime.sh boots on the Stock firmware's applets without the BusyBox" a_missing_busybox_leaves_the_stock_firmware_s_applets
it "runtime.sh boots on the Stock firmware's applets and logs a failing install" a_failing_install_is_logged_and_boot_goes_on
it "runtime.sh leaves a partial install out of PATH and logs its error" a_partial_install_is_logged_and_left_out_of_path
it "runtime.sh leaves a silent partial install out of PATH and logs it" a_silent_partial_install_is_logged_and_left_out_of_path
it "runtime.sh drops a link left from an earlier install" a_link_left_from_an_earlier_install_is_gone
it "runtime.sh keeps no link of a good install after a failing one" a_failing_install_after_a_good_one_leaves_the_stock_firmware_s_applets
it "a good install clears the log of a failed one" a_good_install_clears_the_log_of_a_failed_one
it "writes nothing outside the links folder" nothing_is_written_outside_the_links_folder
it "does not follow a links folder that is a symlink" a_links_folder_that_is_a_symlink_is_not_followed
it "runtime.sh run again drops an inherited links folder when its install fails" a_rerun_whose_install_fails_drops_the_inherited_links_folder
it "runtime.sh run again has the links folder once in PATH" a_good_rerun_has_the_links_folder_once_in_path
it "a failed rerun leaves a shell of the good run a full set of links" a_failed_rerun_leaves_a_shell_of_the_good_run_a_full_set_of_links
it "runtime.sh run again drops every spelling of an inherited links folder" a_rerun_drops_every_spelling_of_the_inherited_links_folder
it "a failing busybox --list is a failed install" a_failing_applet_list_is_a_failed_install
it "an empty busybox --list is a failed install" an_empty_applet_list_is_a_failed_install
it "a link of an Onion tool that cannot be removed is a failed install" a_link_that_cannot_go_is_a_failed_install
it "a failed publish puts the old links folder back" a_failed_publish_puts_the_old_links_folder_back

# The package's BusyBox is the build's shipped variant, the one
# build-busybox.sh --plan names (O2, the device session's winner, #133), byte
# for byte as the build left it in build/out/<variant>/busybox. The build
# pins its date (SOURCE_DATE_EPOCH), so two builds of a variant are the same
# bytes. The package's binary must be there in any checkout; only the byte
# comparison needs a build tree, and without one (no Docker to build in) it is
# skipped, and says so.
SHIPPED=$("$RECIPE/build-busybox.sh" --plan)
BUILT=$RECIPE/build/out/$SHIPPED/busybox
PACKAGED=$STATIC/bin/busybox

the_package_has_an_executable_busybox() {
	[ -f "$PACKAGED" ] || fail "no BusyBox in Onion's bin folder: $PACKAGED"
	[ -x "$PACKAGED" ] || fail "$PACKAGED is not executable"
}

the_package_carries_the_shipped_busybox() {
	cmp -s "$BUILT" "$PACKAGED" || fail "$PACKAGED is not the build's $SHIPPED, $BUILT"
}

it "the package has an executable BusyBox in Onion's bin folder" the_package_has_an_executable_busybox
if [ -f "$BUILT" ]; then
	it "the package carries the build's shipped BusyBox in Onion's bin folder" the_package_carries_the_shipped_busybox
else
	echo "ok - the package carries the build's shipped BusyBox # SKIP no $BUILT: run build-busybox.sh (if Docker is down, run \`colima start\` first)"
fi

finish
