#!/bin/bash
# What build-busybox.sh reads from a BusyBox source without Docker: the
# applets of the Stock firmware's 1.20.2 that the source no longer declares
# (--dropped), which the build compares with dropped-in-1.38.0.txt.
#
#   bash third-party/busybox/tests/build-busybox.test.sh

. "$(dirname "$0")/lib.sh"

dropped() {
	"$RECIPE/build-busybox.sh" --dropped src
}

# declare_all_but <applet>...: a source tree that declares every applet of
# 1.20.2 but the given ones, one per file, in the plain shape.
declare_all_but() {
	local applet skip
	mkdir -p src/all
	while IFS= read -r applet; do
		for skip in "$@"; do
			[ "$applet" != "$skip" ] || continue 2
		done
		echo "//applet:IF_X(APPLET($applet, BB_DIR_BIN, BB_SUID_DROP))"
	done < <(grep -v '^#' "$RECIPE/applets-1.20.2.txt") > src/all/applets.c
}

a_source_that_declares_every_applet_drops_none() {
	declare_all_but
	assert_eq '' "$(dropped)"
}

the_applets_a_source_lacks_are_listed_in_the_order_of_1_20_2() {
	declare_all_but sed catv
	assert_eq 'catv
sed' "$(dropped)"
}

declarations_padded_nested_or_renamed_are_read() {
	declare_all_but uname ip '[[' add-shell
	mkdir -p src/coreutils src/networking src/loginutils
	cat > src/coreutils/uname.c << 'EOF'
//applet:IF_UNAME(APPLET_NOFORK(  uname, uname, BB_DIR_BIN, BB_SUID_DROP, uname))
EOF
	cat > src/networking/ip.h << 'EOF'
//applet:IF_IP(      APPLET_NOEXEC(ip      , ip      , BB_DIR_SBIN, BB_SUID_DROP, ip      ))
EOF
	cat > src/loginutils/add-remove-shell.c << 'EOF'
//applet:IF_ADD_SHELL(   IF_FEATURE_X(APPLET_ODDNAME(add-shell   , add_remove_shell, BB_DIR_USR_SBIN, BB_SUID_DROP, add_shell   )))
//applet:IF_TEST2(APPLET_ODDNAME([[, test, BB_DIR_USR_BIN, BB_SUID_DROP, test2))
EOF
	assert_eq '' "$(dropped)"
}

a_declaration_outside_c_sources_or_applet_lines_does_not_count() {
	declare_all_but sed tar
	mkdir -p src/docs
	echo '//applet:IF_SED(APPLET(sed, BB_DIR_BIN, BB_SUID_DROP))' > src/docs/sed.txt
	echo '// applet:IF_TAR(APPLET(tar, BB_DIR_BIN, BB_SUID_DROP))' > src/docs/tar.c
	assert_eq 'sed
tar' "$(dropped)"
}

a_tree_that_declares_nothing_is_no_busybox() {
	mkdir src
	echo 'int main(void) { return 0; }' > src/main.c
	status=0
	out=$(dropped) || status=$?
	[ "$status" -ne 0 ] || fail "passed on a tree with no applets: $out"
}

it "drops none when the source declares every applet" a_source_that_declares_every_applet_drops_none
it "lists the applets a source lacks, in the order of 1.20.2" the_applets_a_source_lacks_are_listed_in_the_order_of_1_20_2
it "reads declarations padded, nested or renamed" declarations_padded_nested_or_renamed_are_read
it "counts no declaration outside C sources or //applet: lines" a_declaration_outside_c_sources_or_applet_lines_does_not_count
it "fails on a tree that declares no applet" a_tree_that_declares_nothing_is_no_busybox

finish
