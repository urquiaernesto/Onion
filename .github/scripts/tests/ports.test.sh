#!/bin/bash
# ports.mk: how the root Makefile builds the Cargo workspace and where each
# Port's binary goes. cargo and docker are fakes; nothing is compiled.

. "$(dirname "$0")/lib.sh"

# A cargo that leaves one file per Port where a release build would.
a_cargo() {
	fake cargo <<EOF
#!/bin/sh
echo "cargo \$* [ONION_VERSION=\$ONION_VERSION]" >> "\$CALLS"
mkdir -p "$sandbox/out"
for port in \$(ls "$ROOT/ports"); do
	echo "built \$port" > "$sandbox/out/\$port"
done
EOF
}

# make_ports <target> [<variable>...]: the root Makefile, building into the
# sandbox instead of the repo. It runs in the sandbox too, so that what a
# recipe writes to a relative path, as the root Makefile's `cache`, stays out
# of the repo.
make_ports() {
	with_fakes env -u DEBUG -u SANITIZE -u ONION_TOOLCHAIN \
		make -s -C "$sandbox" -f "$ROOT/Makefile" -I "$ROOT" ROOT_DIR="$ROOT" \
		PORTS_OUT="$sandbox/out" BIN_DIR="$sandbox/bin-dir" CACHE="$sandbox/cache" "$@"
}

workspace_is_built_once_locked_for_the_device() {
	a_cargo

	make_ports VERSION_OVERRIDE=9.9.9.9 ports > /dev/null 2>&1 || fail "make ports failed"

	assert_eq "cargo build --release --locked --target armv7-unknown-linux-gnueabihf [ONION_VERSION=9.9.9.9]" "$(calls)"
}

tree_is_installed_in_the_systems_bin() {
	a_cargo

	make_ports ports > /dev/null 2>&1 || fail "make ports failed"

	assert_eq "built tree" "$(cat "$sandbox/bin-dir/tree")"
}

setState_is_installed_in_the_systems_bin() {
	a_cargo

	make_ports ports > /dev/null 2>&1 || fail "make ports failed"

	assert_eq "built setState" "$(cat "$sandbox/bin-dir/setState")"
}

read_uuid_is_installed_in_the_systems_bin() {
	a_cargo

	make_ports ports > /dev/null 2>&1 || fail "make ports failed"

	assert_eq "built read_uuid" "$(cat "$sandbox/bin-dir/read_uuid")"
}

sendUDP_is_installed_in_the_systems_bin() {
	a_cargo

	make_ports ports > /dev/null 2>&1 || fail "make ports failed"

	assert_eq "built sendUDP" "$(cat "$sandbox/bin-dir/sendUDP")"
}

every_port_has_its_line_in_the_table() {
	local port
	for port in $(ls "$ROOT/ports"); do
		grep -Eq "^$port\|" "$ROOT/ports.mk" || fail "no line for $port in the install table"
		# The root Makefile names a program's folder as $(SRC_DIR)/<program>.
		if grep -En "(src|\\$\\(SRC_DIR\\))/$port([^A-Za-z0-9_]|\$)" "$ROOT/Makefile"; then
			fail "the root Makefile still uses the C of $port"
		fi
		[ ! -e "$ROOT/src/$port" ] || fail "the C of $port is still in src/"
	done
}

tree_keeps_the_notice_of_the_code_it_comes_from() {
	# tree.c carried the MIT notice of kddnewton/tree, which that licence
	# wants kept with every substantial portion of the code.
	local line
	for line in \
		"The MIT License (MIT)" \
		"Copyright (c) 2016-present Kevin Newton" \
		"The above copyright notice and this permission notice shall be included in" \
		'THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR'; do
		grep -qF -- "$line" "$ROOT/ports/tree/src/tree.rs" || fail "not in tree.rs: $line"
	done
}

dev_only_turns_on_debug_logging() {
	a_cargo

	make_ports DEBUG=1 ports > /dev/null 2>&1 || fail "make ports failed"

	assert_contains "$(calls)" "cargo build --release --locked --target armv7-unknown-linux-gnueabihf --features onion-system/log-debug "
}

asan_leaves_the_rust_alone() {
	a_cargo

	make_ports DEBUG=1 SANITIZE=1 ports > /dev/null 2>&1 || fail "make ports failed"

	assert_not_contains "$(calls)" "--features"
}

a_failed_build_installs_nothing() {
	fake cargo <<EOF
#!/bin/sh
exit 101
EOF
	if make_ports ports > /dev/null 2>&1; then
		fail "make ports passed"
	fi
	[ ! -e "$sandbox/bin-dir/tree" ] || fail "something was installed"
}

default_goal_is_still_upstreams() {
	assert_eq "all" "$(with_fakes make -s -C "$ROOT" -pn 2> /dev/null | sed -n 's/^\.DEFAULT_GOAL := //p')"
}

make_toolchain_makes_the_image_available_first() {
	fake docker <<EOF
#!/bin/sh
$RECORD
EOF
	make_ports toolchain > /dev/null 2>&1 || fail "make toolchain failed"

	local image
	image=$("$SCRIPTS/toolchain.sh" ref)
	assert_eq "docker image inspect $image" "$(calls | head -1)"
	assert_contains "$(calls | tail -1)" "docker run -it --rm"
	assert_contains "$(calls | tail -1)" " $image /bin/bash"
	assert_not_contains "$(calls)" "docker pull"
	assert_not_contains "$(calls)" "docker push"
}

make_toolchain_builds_an_image_that_was_removed() {
	# A machine that had the image once and lost it: the root Makefile's
	# marker is there and newer than the image's sources, and neither the
	# machine nor the registry has the image.
	fake docker <<EOF
#!/bin/sh
$RECORD
case "\$1 \$2" in
	"image inspect" | "pull "*) exit 1 ;;
	"build "*) cat > /dev/null ;;
esac
EOF
	mkdir "$sandbox/cache"
	touch "$sandbox/cache/.docker"

	make_ports toolchain > /dev/null 2>&1 || fail "make toolchain failed"

	local image
	image=$("$SCRIPTS/toolchain.sh" ref)
	assert_contains "$(calls)" "docker build --platform linux/amd64 --tag $image -
docker run -it --rm"
}

parity_outside_the_image_goes_into_it() {
	fake docker <<EOF
#!/bin/sh
$RECORD
EOF
	make_ports parity > /dev/null 2>&1 || fail "make parity failed"

	echo "$(calls | tail -1)" | grep -Eq '^docker run .* make parity$' ||
		fail "make parity did not run in the image: $(calls)"
}

parity_inside_the_image_builds_and_checks() {
	a_cargo
	fake parity-check <<EOF
#!/bin/sh
$RECORD
EOF
	make_ports ONION_TOOLCHAIN=1 parity PARITY="parity-check" > /dev/null 2>&1 || fail "make parity failed"

	assert_eq "cargo build --release --locked --target armv7-unknown-linux-gnueabihf
parity-check check" "$(calls | sed 's/ \[ONION_VERSION=.*//')"
}

it "the workspace is built with one locked release build for the device, told the version" workspace_is_built_once_locked_for_the_device
it "tree is installed in the system's bin" tree_is_installed_in_the_systems_bin
it "setState is installed in the system's bin" setState_is_installed_in_the_systems_bin
it "read_uuid is installed in the system's bin" read_uuid_is_installed_in_the_systems_bin
it "sendUDP is installed in the system's bin" sendUDP_is_installed_in_the_systems_bin
it "every Port has a line in the install table and no C left to build" every_port_has_its_line_in_the_table
it "the Port of tree keeps the MIT notice its C carried" tree_keeps_the_notice_of_the_code_it_comes_from
it "a dev build only adds debug logging" dev_only_turns_on_debug_logging
it "an asan build leaves the Rust as it is" asan_leaves_the_rust_alone
it "a build that fails installs nothing and fails" a_failed_build_installs_nothing
it "the default goal is still the root Makefile's" default_goal_is_still_upstreams
it "make toolchain makes the derived image available before it uses it, and never pushes" make_toolchain_makes_the_image_available_first
it "make toolchain builds the derived image when the machine lost it, whatever its marker says" make_toolchain_builds_an_image_that_was_removed
it "make parity, outside the image, runs itself inside it" parity_outside_the_image_goes_into_it
it "make parity, inside the image, builds the Ports and checks them" parity_inside_the_image_builds_and_checks

finish
