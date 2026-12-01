# Setting a clock keeps the upper four bits of the post divider's low byte
# and every bit of 0x2B2, and drops the post divider's high byte.
. "$PARITY_DIR/fakes.sh"
model 354
clock_at 1200
register 0x232 0x12A1
register 0x2B2 0xE0C3
after cpuclock 300
registers
