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

	assert_eq "cargo build --release --locked --target armv7-unknown-linux-gnueabihf --workspace --exclude frames [ONION_VERSION=9.9.9.9]" "$(calls)"
}

# ports_in <folder>: the Ports in that folder, the ones with a Cargo.toml,
# one per line.
ports_in() {
	local manifest
	for manifest in "$1"/*/Cargo.toml; do
		[ ! -e "$manifest" ] || basename "$(dirname "$manifest")"
	done
}

every_port_is_installed_where_it_declares() {
	a_cargo
	local port folder count=0

	make_ports ports > /dev/null 2>&1 || fail "make ports failed"

	for port in $(ports_in "$ROOT/ports"); do
		while IFS= read -r folder; do
			count=$((count + 1))
			case $folder in
				'$(BIN_DIR)') folder=$sandbox/bin-dir ;;
				*) fail "the test does not know the folder $folder of $port" ;;
			esac
			assert_eq "built $port" "$(cat "$folder/$port" 2> /dev/null)"
		done < "$ROOT/ports/$port/install"
	done
	[ "$count" -gt 0 ] || fail "no Port declares where it is installed"
}

every_port_and_only_a_port_declares_where_it_is_installed() {
	local folder port
	for folder in "$ROOT"/ports/*/; do
		port=$(basename "$folder")
		if [ -f "$folder/Cargo.toml" ]; then
			[ -s "$folder/install" ] || fail "$port does not declare where it is installed: ports/$port/install"
		else
			[ ! -e "$folder/install" ] || fail "ports/$port/install declares a Port that does not exist"
		fi
	done
}

no_port_keeps_its_c() {
	local port
	for port in $(ports_in "$ROOT/ports"); do
		[ ! -e "$ROOT/src/$port" ] || fail "the C of $port is still in src/"
	done
}

every_folder_of_src_the_makefile_names_exists() {
	# The root Makefile names a program's folder as $(SRC_DIR)/<program>. A
	# merge that unites two sides can bring back the build line of a C
	# that is already deleted.
	local folder
	while read -r folder; do
		[ -d "$ROOT/src/$folder" ] || fail "the root Makefile names src/$folder, which does not exist"
	done <<< "$(grep -o '\$(SRC_DIR)/[A-Za-z0-9_]*' "$ROOT/Makefile" | sed 's|.*/||' | sort -u)"
}

every_folder_of_src_holds_source() {
	# A deleted C can leave its folder behind, empty or with what its build
	# wrote, which git does not show.
	local folder
	for folder in "$ROOT"/src/*/; do
		git -C "$ROOT" ls-files -- "src/$(basename "$folder")" | grep -Eq '\.(c|cpp|h|hpp)$|(^|/)Makefile$' ||
			fail "src/$(basename "$folder") holds no source"
	done
}

# a_port <name> <folder>...: a Port in the sandbox's own ports/, built, that
# declares the given folders.
a_port() {
	local name=$1
	shift
	mkdir -p "$sandbox/ports/$name" "$sandbox/out"
	touch "$sandbox/ports/$name/Cargo.toml"
	printf '%s\n' "$@" > "$sandbox/ports/$name/install"
	echo "built $name" > "$sandbox/out/$name"
}

a_port_goes_to_every_folder_it_declares() {
	fake cargo <<EOF
#!/bin/sh
EOF
	a_port one '$(BIN_DIR)' '$(PACKAGES_APP_DEST)/Battery Monitor/App' '$(INSTALLER_DIR)/bin'

	make_ports PORTS_DIR="$sandbox/ports" PACKAGES_APP_DEST="$sandbox/packages" \
		INSTALLER_DIR="$sandbox/installer" ports > /dev/null 2>&1 || fail "make ports failed"

	assert_eq "built one" "$(cat "$sandbox/bin-dir/one")"
	assert_eq "built one" "$(cat "$sandbox/packages/Battery Monitor/App/one")"
	assert_eq "built one" "$(cat "$sandbox/installer/bin/one")"
}

a_folder_ports_mk_does_not_know_fails() {
	fake cargo <<EOF
#!/bin/sh
EOF
	a_port one '$(SOMEWHERE)/bin'

	if out=$(make_ports PORTS_DIR="$sandbox/ports" ports 2>&1); then
		fail "make ports passed: $out"
	fi
	assert_contains "$out" 'ports/one/install: a folder ports.mk does not know: $(SOMEWHERE)/bin'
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

	assert_contains "$(calls)" "cargo build --release --locked --target armv7-unknown-linux-gnueabihf --workspace --exclude frames --features onion-system/log-debug "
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

	assert_eq "cargo build --release --locked --target armv7-unknown-linux-gnueabihf --workspace --exclude frames
parity-check check" "$(calls | sed 's/ \[ONION_VERSION=.*//')"
}

it "the workspace but its development-machine tools is built with one locked release build for the device, told the version" workspace_is_built_once_locked_for_the_device
it "every Port is installed in every folder it declares" every_port_is_installed_where_it_declares
it "every Port declares where it is installed, and no declaration names a Port that does not exist" every_port_and_only_a_port_declares_where_it_is_installed
it "a Port is installed in each folder it declares, whichever of the root Makefile's folders" a_port_goes_to_every_folder_it_declares
it "a Port that declares a folder ports.mk does not know fails the build" a_folder_ports_mk_does_not_know_fails
it "no Port keeps its C in src/" no_port_keeps_its_c
it "every folder of src/ the root Makefile names exists" every_folder_of_src_the_makefile_names_exists
it "every folder of src/ holds source" every_folder_of_src_holds_source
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
