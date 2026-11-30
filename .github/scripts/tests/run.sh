#!/bin/bash
# Runs every test of the Fork's plumbing: the scripts the workflows, the
# build and OTA rely on. Needs only bash, git and make.
#
#   .github/scripts/tests/run.sh

cd "$(dirname "$0")" || exit 1

status=0
for file in *.test.sh; do
	echo "# $file"
	bash "$file" || status=1
done

if [ "$status" -eq 0 ]; then
	echo "# all tests passed"
else
	echo "# some tests FAILED"
fi
exit "$status"
