#!/bin/bash
# Fork versions: their form, and the order OTA gives them.

. "$(dirname "$0")/lib.sh"

VERSION=$SCRIPTS/version.sh

accepts() {
	"$VERSION" "$@" || fail "refused: version.sh $*"
}

refuses() {
	if "$VERSION" "$@" 2> /dev/null; then
		fail "accepted: version.sh $*"
	fi
}

four_numeric_fields_are_a_fork_version() {
	accepts fork 4.4.0.1
	accepts fork 4.5.0.999
	refuses fork 4.4.0
	refuses fork 4.4.0-beta-20260120
	refuses fork 4.4.0.1-abc1234
	refuses fork v4.4.0.1
	refuses fork 4.4.0.0
	refuses fork 4.4.0.1000
	refuses fork ""
	refuses fork 4.4.0.1.
	refuses fork 4.4..1
	refuses fork 04.4.0.1
	refuses fork 4.4.0.01
}

order_is_numeric_field_by_field() {
	accepts newer 4.4.0.2 4.4.0.1
	accepts newer 4.4.0.10 4.4.0.9
	accepts newer 4.5.0.1 4.4.0.999
	accepts newer 4.10.0.1 4.9.0.1
	refuses newer 4.4.0.1 4.4.0.1
	refuses newer 4.4.0.1 4.4.0.2
	refuses newer 4.4.0.9 4.4.0.10
	refuses newer 4.4.0.2. 4.4.0.1
	refuses newer 4.4..2 4.4.0.1
}

fork_builds_are_newer_than_the_upstream_version_they_contain() {
	accepts newer 4.4.0.1 4.4.0-beta-20260120
	accepts newer 4.4.0.1 4.4.0
	refuses newer 4.4.0-beta-20260120 4.4.0.1
	refuses newer 4.4.0.1 4.5.0-beta-20270101
}

makefile_carries_a_fork_version() {
	accepts fork "$(sed -n 's/^VERSION=//p' "$ROOT/Makefile")"
}

it "a Fork version is four numeric fields, the fourth from 1 to 999" four_numeric_fields_are_a_fork_version
it "versions are ordered field by field as numbers" order_is_numeric_field_by_field
it "a Fork build is newer than the Upstream version it contains" fork_builds_are_newer_than_the_upstream_version_they_contain
it "the Makefile carries a Fork version" makefile_carries_a_fork_version

finish
