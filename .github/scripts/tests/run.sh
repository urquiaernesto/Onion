#!/bin/bash
# Runs every test of the Fork's plumbing: the scripts the workflows, the
# build and OTA rely on. Needs only bash, git and make.
#
#   .github/scripts/tests/run.sh

cd "$(dirname "$0")" || exit 1

# The GitHub runner starts a step with SIGPIPE ignored, and a shell cannot
# stop ignoring a signal it was started with. Ignoring it here too gives
# every test the same start on the development machine as in `ci`: a test
# that needs a program to die from a signal uses one that cannot be ignored.
trap '' PIPE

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
