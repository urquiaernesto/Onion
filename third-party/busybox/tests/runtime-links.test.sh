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
# and catv, an applet the new build lacks.
sdcard() {
	local applet
	mkdir -p sd/.tmp_update/bin stock/bin tmp
	ln -s "$STATIC/script" sd/.tmp_update/script
	# As the real one, --install -s <dir> links each applet to the binary's
	# own absolute path (readlink /proc/self/exe); a name already taken is
	# left alone.
	cat > sd/.tmp_update/bin/busybox <<'FAKE'
#!/bin/bash
self=$(cd "$(dirname "$0")" && pwd -P)/${0##*/}
[ "$1 $2" = '--install -s' ] || exit 1
for applet in sed awk wget; do
	ln -s "$self" "$3/$applet" 2> /dev/null
done
exit 0
FAKE
	printf '#!/bin/sh\necho onion wget\n' > sd/.tmp_update/bin/wget
	for applet in sed wget catv; do
		printf '#!/bin/sh\necho stock %s\n' "$applet" > "stock/bin/$applet"
	done
	chmod +x sd/.tmp_update/bin/* stock/bin/*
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

# The lines of runtime.sh up to the one that puts the links folder first in
# PATH, the end of its BusyBox block. Fails when that line is gone.
RUNTIME_START=$(sed -n '1,/^export PATH="\$busybox_links:/p' "$STATIC/runtime.sh")
case $RUNTIME_START in
	*'export PATH="$busybox_links:'*) ;;
	*) echo 'runtime.sh has no line export PATH="$busybox_links:..."'; exit 1 ;;
esac

# boot <command>: runs RUNTIME_START with the SD card and /tmp moved into the
# sandbox, from the Stock firmware's PATH, and then the given command in the
# same shell. ash looks a command up once and keeps it, so what that command
# finds is what every later command of runtime.sh finds.
boot() {
	{
		echo "$RUNTIME_START" |
			sed -e "s|/mnt/SDCARD|$sandbox/sd|g" -e "s|/tmp/|$sandbox/tmp/|g"
		echo "$1"
	} > boot.sh
	PATH="$sandbox/stock/bin:/usr/bin:/bin" sh boot.sh
}

# ash keeps the path it first found for a command, so a command that ran
# before the links were in PATH would keep the Stock firmware's applet for
# the rest of runtime.sh. Before the call of busybox_links.sh, runtime.sh may
# only have comments, blank lines and plain assignments: no command, and no
# $(...) or `...`, which would run one.
nothing_runs_before_the_links() {
	local line
	while IFS= read -r line; do
		case $line in
			*busybox_links.sh*) return 0 ;;
			*'$('* | *'`'*) fail "runs a command before the links: $line" ;;
			'' | '#'* | 'export '[A-Za-z_]*=* | [A-Za-z_]*=*) ;;
			*) fail "runs a command before the links: $line" ;;
		esac
	done < "$STATIC/runtime.sh"
	fail "runtime.sh never calls busybox_links.sh"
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
		"busybox --install failed (exit 1): busybox: tmp/applets: No space left on device"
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
it "runtime.sh runs no command before it links the applets" nothing_runs_before_the_links
it "runtime.sh finds an applet in the new BusyBox before its first command" an_applet_of_the_new_build_comes_from_it_before_the_first_command
it "runtime.sh finds an applet the new build lacks in the Stock firmware" an_applet_the_new_build_lacks_comes_from_the_stock_firmware
it "runtime.sh still finds Onion's own tool over the applet of its name" an_onion_tool_still_wins_over_the_applet_of_its_name
it "runtime.sh boots on the Stock firmware's applets without the BusyBox" a_missing_busybox_leaves_the_stock_firmware_s_applets
it "runtime.sh boots on the Stock firmware's applets and logs a failing install" a_failing_install_is_logged_and_boot_goes_on
it "writes nothing outside the links folder" nothing_is_written_outside_the_links_folder

# The package's BusyBox is the build's shipped variant, the one
# build-busybox.sh --plan names (O2, the device session's winner, #133), byte
# for byte as the build left it in build/out/<variant>/busybox. The build is
# reproducible, so a fresh build-busybox.sh gives the same bytes. Without a
# build tree (no Docker to build in) the check is skipped, and says so.
SHIPPED=$("$RECIPE/build-busybox.sh" --plan)
BUILT=$RECIPE/build/out/$SHIPPED/busybox

the_package_carries_the_shipped_busybox() {
	local binary=$STATIC/bin/busybox
	[ -f "$binary" ] || fail "no BusyBox in Onion's bin folder"
	cmp -s "$BUILT" "$binary" || fail "$binary is not the build's $SHIPPED, $BUILT"
}

if [ -f "$BUILT" ]; then
	it "the package carries the build's shipped BusyBox in Onion's bin folder" the_package_carries_the_shipped_busybox
else
	echo "ok - the package carries the build's shipped BusyBox # SKIP no $BUILT: run build-busybox.sh (if Docker is down, run \`colima start\` first)"
fi

finish
