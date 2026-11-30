# Up to eight bytes are hashed as one word. Every length from one to eight.
for text in a ab abc abcd abcde abcdef abcdefg abcdefgh; do
	printf %s "$text" | pippi
done
