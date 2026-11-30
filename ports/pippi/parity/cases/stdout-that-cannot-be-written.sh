# A failed write to stdout is not an error.
printf 'abc' | pippi > /dev/full
echo "status ${PIPESTATUS[1]}"
