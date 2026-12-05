# Its one line reaches a pipe when it ends.
printf 'abc' | pippi | head -n 1
echo "status ${PIPESTATUS[1]}"
