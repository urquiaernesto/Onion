# It writes nothing on stderr in a run that works, so a stderr that cannot
# be written changes nothing.
printf 'abc' | pippi 2> /dev/full
echo "status ${PIPESTATUS[1]}"
printf 'abc' | pippi 2>&-
echo "status ${PIPESTATUS[1]}"
