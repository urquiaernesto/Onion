# The clock read divides by the whole register 0x232 plus one.
. "$PARITY_DIR/fakes.sh"
model 354
for divider in 0 1 3 7 15 0x20 0xFFFF; do
	clock_at 1200
	register 0x232 $divider
	echo "== $divider"
	after cpuclock
done
