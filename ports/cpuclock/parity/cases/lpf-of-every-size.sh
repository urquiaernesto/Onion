# Large and small LPF values, the high register with its top bit set.
. "$PARITY_DIR/fakes.sh"
model 354
for high_low in "0 1" "0xFFFF 0xFFFF" "0x8000 0" "0x2E 0x147A" "0x10 0"; do
	set -- $high_low
	pll
	register 0x232 1
	register 0x2A6 $1
	register 0x2A4 $2
	echo "== $high_low"
	after cpuclock
done
