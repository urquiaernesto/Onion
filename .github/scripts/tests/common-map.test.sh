#!/bin/bash
# crates/common-map.md: the one place a Sync cannot check by itself.

. "$(dirname "$0")/lib.sh"

MAP=$ROOT/crates/common-map.md

# rows: "<file of src/common>|<what replaces it>", one per line.
rows() {
	sed -n 's/^| `\([^`]*\)` | \(.*\) |$/\1|\2/p' "$MAP"
}

every_file_of_common_is_listed() {
	local file
	(cd "$ROOT/src/common" && find . -type f | sed 's|^\./||') | while read -r file; do
		rows | grep -q "^$file|" || fail "not in the table: $file"
	done
}

every_row_is_a_file_of_common() {
	rows | while IFS='|' read -r file _; do
		[ -f "$ROOT/src/common/$file" ] || fail "in the table and not in src/common: $file"
	done
}

every_row_says_what_replaces_the_file() {
	rows | while IFS='|' read -r file replaced_by; do
		case "$replaced_by" in
			'not ported yet' | 'none: '?*) ;;
			'`crates/'*'.rs`')
				replaced_by=${replaced_by#\`}
				[ -f "$ROOT/${replaced_by%\`}" ] || fail "$file is replaced by a file that does not exist: $replaced_by"
				;;
			*) fail "$file: not a Rust file, 'not ported yet' or 'none: <reason>': $replaced_by" ;;
		esac
	done
}

every_shared_module_is_in_the_table() {
	# A module of a shared crate that sits where a file of src/common does is
	# that file's replacement, and the table has to say so.
	local module file
	(cd "$ROOT/crates" && find . -path './*/src/*/*.rs' ! -name mod.rs) | while read -r module; do
		file=$(echo "$module" | sed 's|^\./[^/]*/src/||; s|\.rs$||')
		ls "$ROOT/src/common/$file".* > /dev/null 2>&1 || continue
		grep -q "crates/${module#./}" "$MAP" || fail "not in the table: crates/${module#./}"
	done
}

no_file_has_two_rows() {
	local repeated
	repeated=$(rows | cut -d'|' -f1 | sort | uniq -d)
	[ -z "$repeated" ] || fail "more than one row for: $repeated"
}

# shared_bullets: the path each bullet of "Shared Rust with no file in
# `src/common`" opens with, one per line.
shared_bullets() {
	sed -n '/^## Shared Rust with no file in `src\/common`$/,/^## /p' "$MAP" |
		sed -n 's/^- `\([^`]*\)`.*/\1/p'
}

no_shared_rust_has_two_bullets() {
	local repeated
	[ -n "$(shared_bullets)" ] || fail "no bullet under: Shared Rust with no file in src/common"
	repeated=$(shared_bullets | sort | uniq -d)
	[ -z "$repeated" ] || fail "more than one bullet for: $repeated"
}

it "the table lists every file of src/common" every_file_of_common_is_listed
it "no file of src/common has two rows" no_file_has_two_rows
it "no shared Rust with no file in src/common has two bullets" no_shared_rust_has_two_bullets
it "the table lists nothing that is not in src/common" every_row_is_a_file_of_common
it "every row names an existing Rust file, or says not ported yet, or none with a reason" every_row_says_what_replaces_the_file
it "every shared module named after a file of src/common is in the table" every_shared_module_is_in_the_table

finish
