# Input that arrives in pieces is hashed as one text, once stdin ends.
{
	printf 'first, '
	sleep 0.3
	printf 'second, '
	sleep 0.3
	printf 'third'
} | pippi
printf 'first, second, third' | pippi
