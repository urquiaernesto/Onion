# Every pair is one event, written in the order given, with nothing between
# them or after them. The values are the kernel's: released, pressed,
# repeating.
. "$PARITY_DIR/fakes.sh"
: > "$device"
sendkeys $SELECT $PRESSED $START $PRESSED $START $REPEATED $START $RELEASED $SELECT $RELEASED
echo "status $?"
sent
