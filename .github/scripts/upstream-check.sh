#!/bin/bash
# Tells the driver that Upstream has moved. When <upstream-ref> is not an
# ancestor of <fork-ref>, opens one issue labelled needs-triage, or updates
# the one still open, listing the commits a Sync would bring in three groups:
#
#   Touches ported C          the change has to be carried into a Port
#   Touches C not yet ported  the C merges; the program is still to be ported
#   Shell or other only       merges by itself
#
# A commit is listed once, in the first group it fits.
#
#   upstream-check.sh <fork-ref> <upstream-ref> <upstream-url>
#
# How a path is grouped follows the layout of ADR 0005 and the rule of
# ADR 0001: a program is ported when the Fork has ports/<program>, and every
# change under src/common counts as touching ported C. include/ and test/
# hold C until the Fork deletes them.

set -euo pipefail

[ $# -eq 3 ] || {
	echo "usage: upstream-check.sh <fork-ref> <upstream-ref> <upstream-url>" >&2
	exit 2
}
fork=$1 upstream=$2 url=$3

title="Upstream has new commits"

if git merge-base --is-ancestor "$upstream" "$fork"; then
	echo "The Fork holds everything Upstream has."
	exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
: > "$work/ported"
: > "$work/unported"
: > "$work/other"

in_fork() {
	git cat-file -e "$fork:$1" 2> /dev/null
}

# list <commit>: appends the commit to the file of its group.
list() {
	local sha=$1 group=other touched="" paths path name subject
	paths=$(git -c core.quotePath=false diff-tree --no-commit-id --name-only -r "$sha")
	while IFS= read -r path; do
		case "$path" in
			src/common/*)
				name=src/common
				group=ported
				;;
			src/*/*)
				name=${path#src/}
				name=${name%%/*}
				if in_fork "ports/$name"; then
					group=ported
				elif [ "$group" = other ]; then
					group=unported
				fi
				;;
			include/* | test/*)
				name=${path%%/*}
				if ! in_fork "$name"; then
					group=ported
				elif [ "$group" = other ]; then
					group=unported
				fi
				;;
			*)
				continue
				;;
		esac
		case ", $touched, " in
			*", $name, "*) ;;
			*) touched=${touched:+$touched, }$name ;;
		esac
	done <<-EOF
		$paths
	EOF

	# Quoted as code, a subject cannot mention a person or link an issue.
	subject=$(git log -1 --format=%s "$sha")
	subject=${subject//\`/\'}
	echo "- [\`${sha:0:7}\`]($url/commit/$sha) \`$subject\`${touched:+ ($touched)}" >> "$work/$group"
}

count=0
for sha in $(git rev-list --reverse --no-merges "$fork..$upstream"); do
	list "$sha"
	count=$((count + 1))
done

section() {
	echo
	echo "## $1"
	echo
	if [ -s "$2" ]; then
		cat "$2"
	else
		echo "None."
	fi
}

head=$(git rev-parse "$upstream")
{
	echo "Upstream's \`main\` is at [\`${head:0:7}\`]($url/commit/$head) and the Fork has not merged it: $count new commits, oldest first. A Sync is due before the next Candidate."
	section "Touches ported C" "$work/ported"
	section "Touches C not yet ported" "$work/unported"
	section "Shell or other only" "$work/other"
	echo
	echo "Written by the \`upstream-check\` workflow on $(date -u +%Y-%m-%d). It rewrites this issue while it stays open."
} > "$work/body"

open=$(gh issue list --state open --limit 1000 --json number,title \
	--jq "[.[] | select(.title == \"$title\")][0].number // empty")

if [ -n "$open" ]; then
	gh issue edit "$open" --body-file "$work/body"
else
	gh issue create --title "$title" --label needs-triage --body-file "$work/body"
fi
