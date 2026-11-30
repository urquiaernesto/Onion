# The sizes right at where the C's buffer of 1024 bytes fills and doubles,
# and input where every byte differs from its neighbours.
#
# Captured on the device: see "Where the captures come from" in inventory.md.
for size in 1023 1025 2047 2049 4097 70001 299999; do
	head -c "$size" /dev/zero | tr '\0' 'x' | pippi
done
seq 1 20000 | pippi
