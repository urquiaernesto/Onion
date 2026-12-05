# With the LPF registers at zero the clock is read from the low byte of
# three others.
. "$PARITY_DIR/fakes.sh"
model 354
pll
register 0x232 1
register 0x2C0 0x7A
register 0x2C1 0x14
register 0x2C2 0xFF2E
after cpuclock
