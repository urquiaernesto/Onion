#!/bin/bash
# Fork versions (ADR 0003): <numeric part of the adopted Upstream version>.<N>
#
#   version.sh fork <version>    succeeds when <version> has the Fork's form
#   version.sh newer <a> <b>     succeeds when OTA would rank <a> above <b>
#
# The order is the one ota_update.sh applies: only the part before the first
# "-" counts, read as up to four numeric fields of three digits each.

set -euo pipefail

die() {
	echo "version.sh: $1" >&2
	exit 2
}

key() {
	local numeric=${1%%-*} a b c d rest field
	IFS=. read -r a b c d rest <<-EOF
		$numeric
	EOF
	for field in "$a" "${b:=0}" "${c:=0}" "${d:=0}"; do
		case "$field" in
			'' | *[!0-9]*) die "not a version: $1" ;;
		esac
	done
	[ -z "$rest" ] || die "more than four fields: $1"
	printf '%d%03d%03d%03d\n' "$((10#$a))" "$((10#$b))" "$((10#$c))" "$((10#$d))"
}

is_fork_version() {
	local a b c d rest field
	IFS=. read -r a b c d rest <<-EOF
		$1
	EOF
	[ -z "$rest" ] || return 1
	for field in "$a" "$b" "$c" "$d"; do
		case "$field" in
			'' | *[!0-9]* | ????*) return 1 ;;
		esac
	done
	[ "$((10#$d))" -ge 1 ]
}

case "${1:-}" in
	fork)
		[ $# -eq 2 ] || die "usage: version.sh fork <version>"
		is_fork_version "$2"
		;;
	newer)
		[ $# -eq 3 ] || die "usage: version.sh newer <a> <b>"
		a=$(key "$2")
		b=$(key "$3")
		[ "$a" -gt "$b" ]
		;;
	*)
		die "usage: version.sh fork <version> | newer <a> <b>"
		;;
esac
