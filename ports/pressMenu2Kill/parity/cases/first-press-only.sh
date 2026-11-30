# It stops reading at the first press of MENU: `pkill` runs once, however
# many presses the device still holds.
. "$PARITY_DIR/fakes.sh"
fake_pkill
{
	event $EV_KEY $A $PRESSED
	event $EV_KEY $MENU $PRESSED
	event $EV_SYN 0 0
	event $EV_KEY $MENU $RELEASED
	event $EV_KEY $MENU $PRESSED
} > "$device"
pressMenu2Kill retroarch
echo "status $?"
killed
