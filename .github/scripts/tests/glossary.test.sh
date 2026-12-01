#!/bin/bash
# GLOSSARY.md: the terms it lists under Avoid stay out of the Fork's text.

. "$(dirname "$0")/lib.sh"

# The Fork's own files. Upstream's (src/, static/, website/ and the rest)
# keep their words: a Sync brings them as they are.
FORK_PATHS=".cargo .github CLAUDE.md Cargo.toml Dockerfile crates device-captures docs ports ports.mk rust-toolchain.toml tools"

# The Avoid terms a plain match finds with no false positive, as
# case-sensitive extended regular expressions. Most are left out: words like
# origin, update, stage, batch, menu, snapshot or Flip mean other things too,
# and MM is a part of HH:MM.
AVOIDED=(
	'the Plus'
	'MMP'
	'Flip V1'
	'golden files?'
)

# A term matches as whole words only.
BEFORE='(^|[^A-Za-z0-9_])'
AFTER='([^A-Za-z0-9_]|$)'

no_fork_file_uses_an_avoided_term() {
	local term found
	for term in "${AVOIDED[@]}"; do
		# shellcheck disable=SC2086
		found=$(cd "$ROOT" && git grep -nIE "$BEFORE$term$AFTER" -- $FORK_PATHS ':!.github/scripts/tests/glossary.test.sh')
		[ -z "$found" ] || fail "a term GLOSSARY.md lists under Avoid: $term
$found"
	done
}

every_fork_path_exists() {
	local path
	for path in $FORK_PATHS; do
		[ -e "$ROOT/$path" ] || fail "not in the tree: $path"
	done
}

it "no file of the Fork uses a term the glossary lists under Avoid" no_fork_file_uses_an_avoided_term
it "every path the glossary check reads exists" every_fork_path_exists

finish
