#!/bin/bash
# The gates of a Candidate that are not `ci` (ADR 0003): it is cut from main,
# the Sync is done, and its version is greater than the last one published.
#
#   candidate-gates.sh <ref> <commit> <upstream-ref> <version>
#
# Reads the Fork's releases with gh, from the repository of the working
# directory or GH_REPO.

set -euo pipefail

[ $# -eq 4 ] || {
	echo "usage: candidate-gates.sh <ref> <commit> <upstream-ref> <version>" >&2
	exit 2
}
ref=$1 commit=$2 upstream=$3 version=$4

scripts=$(cd "$(dirname "$0")" && pwd)

refuse() {
	echo "Refused: $1" >&2
	exit 1
}

[ "$ref" = refs/heads/main ] ||
	refuse "a Candidate is published from main, not from $ref."

"$scripts/version.sh" fork "$version" ||
	refuse "$version is not a Fork version (four numeric fields, such as 4.4.0.1). Fix the VERSION line of the Makefile."

git merge-base --is-ancestor "$upstream" "$commit" ||
	refuse "the Sync is not done: Upstream's main is not an ancestor of $commit."

gh api 'repos/{owner}/{repo}/releases' --paginate --jq '.[].assets[].name' |
	sed -n 's/^Onion-v\(.*\)\.zip$/\1/p' |
	while read -r published; do
		"$scripts/version.sh" newer "$version" "$published" ||
			refuse "$version is not greater than $published, which the Fork already published. Raise the VERSION line of the Makefile."
	done

echo "Candidate $version passes: cut from main, Sync done, version new."
