# A post divider that is no power of two from the one it wants is shifted
# forever: here 3 can never become 4. The case stops it.
. "$PARITY_DIR/fakes.sh"
model 354
clock_at 1200
register 0x232 2
after timeout 5 cpuclock 600
