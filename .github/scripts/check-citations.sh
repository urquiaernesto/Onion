#!/bin/bash
# Fails when an issue body cites a repo file that does not exist on GitHub.
# Run it on the body before `gh issue create`.
#
#   check-citations.sh [<body-file>]     (reads the body on stdin without one)
#   gh issue view 107 --json body --jq .body | check-citations.sh
#
# Prints one line per missing citation and exits 1 when there is any, or 2
# on a usage error (more than one argument, a body file it cannot read).
# Citations are of two kinds:
#
#   `docs/research/note.md:12`   a backticked path whose first component is
#                                at the top of the repo on the default ref;
#                                a trailing :<line>, :L<line>, :<line>:<col>,
#                                :<a>-<b> or #anchor and a leading ./ are dropped, and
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

die() {
	echo "check-citations.sh: $1" >&2
	exit 2
}

[ $# -le 1 ] || die "usage: check-citations.sh [<body-file>]"
if [ $# -eq 1 ]; then
	[ -f "$1" ] && [ -r "$1" ] || die "cannot read the body file: $1"
	body=$(cat "$1")
else
	body=$(cat)
fi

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
	token=${token#./}
	token=${token%%#*}
	token=$(printf '%s' "$token" | sed -E 's/:L?[0-9]+(-L?[0-9]+)?(:[0-9]+)?$//')
	is_top "${token%%/*}" || continue
	check_path "$default_ref" "$token"
done < <(printf '%s\n' "$body" | grep -oE '`[^`]+`' || true)

# readable_ref <ref>: prints the name <ref> is read at when the remote has it:
# one of its branches, or a commit one of its branches contains.
readable_ref() {
	local ref=$1
	if git rev-parse -q --verify "refs/remotes/$remote/$ref^{commit}" > /dev/null; then
		echo "$remote/$ref"
	elif [[ "$ref" =~ ^[0-9a-f]{7,40}$ ]] &&
		git rev-parse -q --verify "$ref^{commit}" > /dev/null 2>&1 &&
		[ -n "$(git for-each-ref --contains "$ref" "refs/remotes/$remote/")" ]; then
		echo "$ref"
	else
		return 1
	fi
}

# check_url <ref/path>: the part of a blob or tree URL after blob/ or tree/.
# A branch name may hold slashes, so the ref is the longest prefix the remote
# has.
check_url() {
	local ref_and_path=$1 ref=$1 path="" name
	while ! name=$(readable_ref "$ref"); do
		case "$ref" in
			*/*)
				path=${ref##*/}${path:+/$path}
				ref=${ref%/*}
				;;
			*)
				echo "missing: $ref_and_path (no such ref on $remote)"
				missing=1
				return
				;;
		esac
	done
	check_path "$name" "$path"
}

while IFS= read -r url; do
	url=${url%%[#?]*}
	while [[ "$url" == *[./,\;:] ]]; do # sentence punctuation after a bare URL
		url=${url%?}
	done
	# Drop https://github.com/<owner>/<repo>/<blob|tree>/, in whatever case
	# grep matched it.
	url=${url#*://}
	for _ in host owner repo kind; do
		url=${url#*/}
	done
	check_url "$url"
done < <(printf '%s\n' "$body" | grep -oiE 'https://github\.com/urquiaernesto/onion/(blob|tree)/[^][:space:])>"`'"'"']+' || true)

exit "$missing"
