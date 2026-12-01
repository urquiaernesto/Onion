# Past 2147 MHz the clock in Hz no longer fits the C's `int`.
. "$PARITY_DIR/fakes.sh"
model 354
for mhz in 2147 2148 2200 2400; do
	clock_at 1200
	echo "== $mhz"
	after cpuclock $mhz
	registers
done
