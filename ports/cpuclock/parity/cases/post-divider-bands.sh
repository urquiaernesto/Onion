# Each band of clocks has its post divider: 2 from 800 MHz, 4 from 400,
# 8 from 200, 16 below. Each run starts from 1200 MHz.
. "$PARITY_DIR/fakes.sh"
model 354
for mhz in 2400 800 799 400 399 200 199 100; do
	clock_at 1200
	echo "== $mhz"
	after cpuclock $mhz
	registers
done
