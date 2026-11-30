#!/bin/bash
# Runs every test of the Fork's plumbing scripts. Needs only bash and git.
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
