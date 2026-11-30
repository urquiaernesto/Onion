# It reads stdin and writes stdout, and touches no file.
printf 'abc' | pippi > /dev/null
echo "everything there is:"
find . | LC_ALL=C sort
