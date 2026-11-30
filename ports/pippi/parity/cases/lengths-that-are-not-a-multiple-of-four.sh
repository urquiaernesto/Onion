# Past eight bytes, a text whose length is not a multiple of four makes the C
# read a word from an address that is not aligned. The device's kernel lets
# it; qemu kills the C for it.
#
# Captured on the device: see "Where the captures come from" in inventory.md.
text=$(printf 'The quick brown fox jumps over the lazy dog. %.0s' 1 2 3)
for length in 9 10 11 13 14 15 17 18 19 30 31 33 47 49 63 65 66 99 101 135; do
	printf %s "${text:0:length}" | pippi
done
