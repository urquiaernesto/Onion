# A stdout that cannot be written is not an error, and the clock is set.
. "$PARITY_DIR/fakes.sh"
model 354
clock_at 1200
status=0
cpuclock 600 >&- || status=$?
echo "status $status"
status=0
cpuclock >&- || status=$?
echo "status $status"
registers
