# From 100 MHz (post divider 16) up to 1200: the divider halves step by step
# after the LPF.
. "$PARITY_DIR/fakes.sh"
model 354
clock_at 1200
register 0x232 15
after cpuclock 1200
registers
