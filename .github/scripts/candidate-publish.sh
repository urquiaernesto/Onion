#!/bin/bash
# Publishes a built Candidate: moves the tag `latest` to its commit and
# attaches its zip to a prerelease under that tag, which is what the beta
# channel of OTA reads. The Candidate it replaces loses its release; stable
# releases are never touched.
#
#   candidate-publish.sh <version> <commit> <zip>
#
# Run candidate-gates.sh and `ci` first. Uses gh on the repository of the
# working directory or GH_REPO, and pushes the tag to origin.

set -euo pipefail

[ $# -eq 3 ] || {
	echo "usage: candidate-publish.sh <version> <commit> <zip>" >&2
	exit 2
}
version=$1 commit=$2 zip=$3

if [ "$(basename "$zip")" != "Onion-v$version.zip" ] || [ ! -s "$zip" ]; then
	echo "Refused: $zip is not the build of $version (expected a file named Onion-v$version.zip)." >&2
	exit 1
fi

# The tag moves first: if the push is refused, the Candidate that was there
# keeps its release.
git push --force origin "$commit:refs/tags/latest"

if gh release view latest > /dev/null 2>&1; then
	gh release delete latest --yes
fi

gh release create latest --verify-tag --prerelease \
	--title "Onion V$version" \
	--notes "Candidate $version, built from $commit. It becomes the stable release unchanged once it passes its session on the device." \
	"$zip"
