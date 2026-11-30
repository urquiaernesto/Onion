#!/bin/bash
# Promotes the Candidate under `latest` to stable (ADR 0003): downloads its
# zip and publishes that same file as the release v<version>, tagging the
# Candidate's commit. Nothing is rebuilt, because the version is compiled
# into the programs and a rebuild would publish bytes that never ran on the
# device.
#
#   promote.sh <version typed by the driver> <confirmed: true|false>
#
# Uses gh on the repository of the working directory or GH_REPO, and reads
# tags from origin.

set -euo pipefail

[ $# -eq 2 ] || {
	echo "usage: promote.sh <version> <confirmed>" >&2
	exit 2
}
version=$1 confirmed=$2

scripts=$(cd "$(dirname "$0")" && pwd)

refuse() {
	echo "Refused: $1" >&2
	exit 1
}

[ "$confirmed" = true ] ||
	refuse "confirm that the Candidate was installed by OTA from the previous stable (the first build: by SD card) and passed its session on the device."

"$scripts/version.sh" fork "$version" ||
	refuse "$version is not a Fork version (four numeric fields, such as 4.4.0.1)."

assets=$(gh release view latest --json assets --jq '.assets[].name') ||
	refuse "there is no Candidate: no release is tagged latest."
candidate=$(echo "$assets" | sed -n 's/^Onion-v\(.*\)\.zip$/\1/p')
[ "$candidate" = "$version" ] ||
	refuse "the Candidate under latest is ${candidate:-unreadable}, not $version."

stable_tag=$(git ls-remote --tags origin "refs/tags/v$version")
[ -z "$stable_tag" ] ||
	refuse "the tag v$version already exists. A published release is never replaced; a bad stable is fixed forward with the next number."

# A lightweight tag lists its commit; an annotated one lists it second, peeled.
commit=$(git ls-remote --tags origin refs/tags/latest 'refs/tags/latest^{}' | tail -n 1 | cut -f1)
[ -n "$commit" ] ||
	refuse "the tag latest is missing from origin."

download=$(mktemp -d)
trap 'rm -rf "$download"' EXIT

gh release download latest --pattern "Onion-v$version.zip" --dir "$download"

gh release create "v$version" --target "$commit" --latest \
	--title "Onion V$version" \
	--notes "Stable release $version: the Candidate built from $commit, promoted unchanged after its session on the device." \
	"$download/Onion-v$version.zip"
