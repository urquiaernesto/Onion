# Only a key event with the code of MENU and the value of a press counts.
# Everything else is read and ignored, and when the device has no more to
# give the program ends with status 0 and nobody killed.
. "$PARITY_DIR/fakes.sh"
fake_pkill
{
	event $EV_KEY $A $PRESSED
	event $EV_SYN 0 0
	event $EV_KEY $A $RELEASED
	event $EV_KEY $MENU $RELEASED
	event $EV_KEY $MENU $REPEATED
	event $EV_KEY $POWER $PRESSED
	# The numbers of a press of MENU in an event that is not a key's.
	event $EV_REL $MENU $PRESSED
	event $EV_SYN $MENU $PRESSED
	# Values and codes that only share their low bits with a press of MENU.
	event $EV_KEY $MENU 257
	event $EV_KEY $MENU -1
	event $EV_KEY 257 $PRESSED
} > "$device"
pressMenu2Kill retroarch
echo "status $?"
killed
