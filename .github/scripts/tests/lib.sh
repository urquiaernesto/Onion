# Sourced by every *.test.sh. Needs only bash (3.2 or later) and git.

TESTS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$TESTS_DIR/../../.." && pwd)
SCRIPTS=$ROOT/.github/scripts

SCRATCH=$(mktemp -d)
trap 'rm -rf "$SCRATCH"' EXIT

# `ci` hands every job a registry token. A test sees one only when it sets it.
unset GHCR_TOKEN

passed=0
failed=0

# it "<what the code does>" <function>
# Runs the function in a subshell with its own empty sandbox as working
# directory. The test fails when the function exits non-zero or `fail` was
# called anywhere in it.
it() {
	local name=$1 fn=$2 out
	sandbox=$SCRATCH/$((passed + failed))
	mkdir -p "$sandbox/bin"
	CALLS=$sandbox/calls
	GITHUB=$sandbox/github
	FAILURES=$sandbox/failures
	mkdir -p "$GITHUB"
	: > "$CALLS"
	export CALLS GITHUB FAILURES
	if out=$(cd "$sandbox" && "$fn" 2>&1) && [ ! -e "$FAILURES" ]; then
		passed=$((passed + 1))
		echo "ok - $name"
	else
		failed=$((failed + 1))
		echo "not ok - $name"
		# What `fail` said, when the function's output does not carry it.
		if [ -e "$FAILURES" ] && [ "${out#*"$(cat "$FAILURES")"}" = "$out" ]; then
			out=$out${out:+$'\n'}$(cat "$FAILURES")
		fi
		echo "$out" | sed 's/^/    /'
	fi
}

finish() {
	[ "$failed" -eq 0 ]
	exit
}

# fail <why>: ends the test as failed. Inside a pipeline or a command
# substitution `exit` leaves only that subshell and the function goes on, so
# the failure is also written down where `it` looks for it.
fail() {
	echo "$1"
	[ -z "${FAILURES:-}" ] || echo "$1" >> "$FAILURES"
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

# fake <name>: installs the script read from stdin as a command that
# shadows the real one for the code under test.
fake() {
	cat > "$sandbox/bin/$1"
	chmod +x "$sandbox/bin/$1"
}

# Every fake starts by recording how it was called, one line per call.
RECORD='echo "$(basename "$0") $*" >> "$CALLS"'

# with_fakes <command...>: runs the command with the fakes first on PATH:
# the ones the test wrote, then the ones in fakes/.
with_fakes() {
	PATH="$sandbox/bin:$TESTS_DIR/fakes:/usr/bin:/bin" "$@"
}

calls() {
	cat "$CALLS"
}

# fork_repo: a work tree with one commit on main and a bare repository as
# its origin, standing in for the Fork on GitHub.
fork_repo() {
	git init -q --bare "$sandbox/origin.git"
	git init -q "$sandbox/fork"
	cd "$sandbox/fork" || exit 1
	git symbolic-ref HEAD refs/heads/main
	git config user.name test
	git config user.email test@example.invalid
	git config commit.gpgsign false
	git remote add origin "$sandbox/origin.git"
	commit "base" README
	git push -q origin main
}

# commit <subject> <path>...: one commit that changes every given path.
commit() {
	local subject=$1 path
	shift
	for path in "$@"; do
		mkdir -p "$(dirname "$path")"
		echo "$subject" >> "$path"
		git add "$path"
	done
	git commit -q -m "$subject"
}
