# The device is opened for writing only, from its start, and is neither
# emptied nor added to: on a file, the events replace the ones it began
# with and the rest stay.
. "$PARITY_DIR/fakes.sh"
{
	event $EV_KEY $A $PRESSED
	event $EV_SYN 0 0
	event $EV_KEY $A $RELEASED
	event $EV_SYN 0 0
	head -c 5 /dev/zero
} > "$device"
sendkeys $MENU $PRESSED $MENU $RELEASED
echo "status $?"
sent
