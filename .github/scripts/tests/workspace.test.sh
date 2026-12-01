#!/bin/bash
# The Cargo workspace: what holds for every member, whichever ticket added it.

. "$(dirname "$0")/lib.sh"

# members: the folder of every member of the workspace, one per line, its
# globs expanded.
members() {
	local pattern folder
	for pattern in $(sed -n 's/^members = \[\(.*\)\]$/\1/p' "$ROOT/Cargo.toml" | tr -d '",'); do
		for folder in "$ROOT"/$pattern; do
			[ ! -f "$folder/Cargo.toml" ] || echo "${folder#"$ROOT"/}"
		done
	done
}

# crate_roots <member>: every file of that member a crate starts from.
crate_roots() {
	local file
	for file in "$ROOT/$1"/src/lib.rs "$ROOT/$1"/src/main.rs "$ROOT/$1"/src/bin/*.rs \
		"$ROOT/$1"/tests/*.rs "$ROOT/$1"/examples/*.rs "$ROOT/$1"/benches/*.rs "$ROOT/$1"/build.rs; do
		[ ! -f "$file" ] || echo "${file#"$ROOT"/}"
	done
}

every_crate_but_the_platform_forbids_unsafe() {
	# ADR 0004: `unsafe` stays in onion-platform, the shared code that talks
	# to the hardware and the system.
	local member root count=0
	while read -r member; do
		[ "$member" != crates/onion-platform ] || continue
		while read -r root; do
			[ -n "$root" ] || continue
			count=$((count + 1))
			grep -qx '#!\[forbid(unsafe_code)\]' "$ROOT/$root" || fail "$root does not forbid unsafe code"
		done <<< "$(crate_roots "$member")"
	done <<< "$(members)"
	[ "$count" -gt 0 ] || fail "no crate root found"
}

it "every crate of the workspace but onion-platform forbids unsafe code in each of its roots" every_crate_but_the_platform_forbids_unsafe

finish
