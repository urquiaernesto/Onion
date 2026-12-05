# Sourced by every *.test.sh of the BusyBox recipe. Needs bash (3.2 or later)
# and the usual Unix tools. A small copy of .github/scripts/tests/lib.sh,
# which lives only on integration branches that have not reached main yet:
# when one of them lands, these tests move there and source that one.

set -u

RECIPE=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRATCH=$(mktemp -d)
trap 'rm -rf "$SCRATCH"' EXIT

passed=0
failed=0

# it "<what the code does>" <function>: runs the function in a subshell with
# its own empty sandbox as working directory.
it() {
	local name=$1 fn=$2 out
	sandbox=$SCRATCH/$((passed + failed))
	mkdir -p "$sandbox/bin"
	if out=$(cd "$sandbox" && "$fn" 2>&1); then
		passed=$((passed + 1))
		echo "ok - $name"
	else
		failed=$((failed + 1))
		echo "not ok - $name"
		echo "$out" | sed 's/^/    /'
	fi
}

fail() {
	echo "$1"
	exit 1
}

assert_eq() {
	[ "$1" = "$2" ] || fail "expected: $1
actual:   $2"
}

assert_contains() {
	case "$1" in
		*"$2"*) ;;
		*) fail "expected to find: $2
in: $1" ;;
	esac
}

assert_not_contains() {
	case "$1" in
		*"$2"*) fail "expected not to find: $2
in: $1" ;;
	esac
}

# fake <name>: the script read from stdin, as a command that shadows the real
# one for the check.
fake() {
	cat > "$sandbox/bin/$1"
	chmod +x "$sandbox/bin/$1"
}

finish() {
	[ "$failed" -eq 0 ]
	exit
}
