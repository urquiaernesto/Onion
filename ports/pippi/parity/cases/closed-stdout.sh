printf 'abc' | pippi >&-
echo "status ${PIPESTATUS[1]}"
