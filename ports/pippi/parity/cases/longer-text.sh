# Past eight bytes the text is hashed in pairs of words, one from each end.
# The lengths around where the number of pairs changes.
text=$(printf 'The quick brown fox jumps over the lazy dog. %.0s' 1 2 3)
for length in 12 16 20 28 32 36 44 48 52 64 68 100; do
	printf %s "${text:0:length}" | pippi
done
