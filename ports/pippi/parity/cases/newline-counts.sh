# Every byte counts, the newline `echo` adds too.
printf 'abc' | pippi
echo abc | pippi
printf 'abc\n\n' | pippi
printf '\n' | pippi
