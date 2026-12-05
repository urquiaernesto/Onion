#!/bin/bash
# Fails when an issue body cites a repo file that does not exist on GitHub.
# Run it on the body before `gh issue create`.
#
#   check-citations.sh [<body-file>]     (reads the body on stdin without one)
#   gh issue view 107 --json body --jq .body | check-citations.sh
#
# Prints one line per missing citation and exits 1 when there is any.
# Citations are of two kinds:
#
#   `docs/research/note.md:12`   a backticked path whose first component is
#                                at the top of the repo on the default ref;
#                                a trailing :<line> or #anchor is dropped, and
#                                tokens holding < > * $ or a space are skipped
#   https://github.com/urquiaernesto/Onion/blob/<ref>/<path>
#                                (or tree/) checked on <ref>; a ref the remote
#                                does not have is itself a missing citation
#
# Only the remote-tracking refs count, so a file that exists only locally
# fails. The environment can change:
#
#   CITATIONS_REMOTE    the remote standing for GitHub (origin)
#   CITATIONS_REF       the ref plain paths are checked on (<remote>/main)
#   CITATIONS_NO_FETCH  when set, skip the `git fetch --prune` of the remote

set -euo pipefail

remote=${CITATIONS_REMOTE:-origin}
default_ref=${CITATIONS_REF:-$remote/main}

body=$(cat "${1:-/dev/stdin}")

# A branch deleted on GitHub lingers as a remote-tracking ref until pruned.
if [ -z "${CITATIONS_NO_FETCH:-}" ]; then
	git fetch -q --prune "$remote"
fi

missing=0

check_path() {
	local ref=$1 path=$2
	if ! git cat-file -e "$ref:$path" 2> /dev/null; then
		echo "missing: $path (not on $ref)"
		missing=1
	fi
}

# The entries at the top of the repo: a backticked token is a citation only
# when its first component is one of them.
top=$(git ls-tree --name-only "$default_ref")

is_top() {
	printf '%s\n' "$top" | grep -qxF -- "$1"
}

while IFS= read -r token; do
	token=${token#\`}
	token=${token%\`}
	case "$token" in
		*[\<\>\*\$\ ]*) continue ;; # a placeholder, a glob or a command
	esac
	token=${token%%#*}
	token=$(printf '%s' "$token" | sed -E 's/:[0-9]+(-[0-9]+)?$//')
	is_top "${token%%/*}" || continue
	check_path "$default_ref" "$token"
done < <(printf '%s\n' "$body" | grep -oE '`[^`]+`' || true)

# check_url <ref/path>: the part of a blob or tree URL after blob/ or tree/.
# A branch name may hold slashes, so the ref is the longest prefix that is a
# branch on the remote (or a commit).
check_url() {
	local rest=$1 ref=$1 path=""
	while :; do
		if git rev-parse -q --verify "refs/remotes/$remote/$ref^{commit}" > /dev/null; then
			check_path "$remote/$ref" "$path"
			return
		fi
		if git rev-parse -q --verify "$ref^{commit}" > /dev/null 2>&1 &&
			[[ "$ref" =~ ^[0-9a-f]{7,40}$ ]]; then
			check_path "$ref" "$path"
			return
		fi
		case "$ref" in
			*/*)
				path=${ref##*/}${path:+/$path}
				ref=${ref%/*}
				;;
			*) break ;;
		esac
	done
	echo "missing: $rest (no such ref on $remote)"
	missing=1
}

while IFS= read -r url; do
	url=${url%%[#?]*}
	while [[ "$url" == *[./,\;:] ]]; do # sentence punctuation after a bare URL
		url=${url%?}
	done
	check_url "$(printf '%s' "$url" | sed -E 's#^https://github\.com/[^/]+/[^/]+/(blob|tree)/##')"
done < <(printf '%s\n' "$body" | grep -oiE 'https://github\.com/urquiaernesto/onion/(blob|tree)/[^][:space:])>"`'"'"']+' || true)

exit "$missing"
