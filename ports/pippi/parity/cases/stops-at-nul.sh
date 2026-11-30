# The text ends at its first NUL byte: what follows is read and not hashed.
printf 'abc' | pippi
printf 'abc\0def' | pippi
printf '\0abc' | pippi
printf '\0' | pippi
printf 'a rom path longer than a word!!!\0and the rest' | pippi
printf 'a rom path longer than a word!!!' | pippi
