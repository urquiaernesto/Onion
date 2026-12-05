# It takes no arguments: whatever it is given, it hashes stdin.
printf 'named.txt' > named.txt
printf 'on stdin' | pippi
printf 'on stdin' | pippi named.txt
printf 'on stdin' | pippi --help -h -x "from the arguments"
echo "status ${PIPESTATUS[1]}"
