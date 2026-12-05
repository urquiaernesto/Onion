# Input of any size is read whole. The sizes around where the C's buffer of
# 1024 bytes fills and doubles.
for size in 1020 1024 1028 2044 2048 2052 4096 70000 300000; do
	head -c "$size" /dev/zero | tr '\0' 'x' | pippi
done
# And one where every byte differs from its neighbours.
seq 1 20001 | pippi
