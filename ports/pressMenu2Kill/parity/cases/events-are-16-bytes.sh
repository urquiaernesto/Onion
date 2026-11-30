# The device is read 16 bytes at a time, and what those hold is the event:
# after 8 stray bytes a press of MENU is no longer one, and the 8 bytes left
# at the end are not an event.
. "$PARITY_DIR/fakes.sh"
fake_pkill
{
	head -c 8 /dev/zero
	event $EV_KEY $MENU $PRESSED
} > "$device"
pressMenu2Kill retroarch
echo "status $?"
killed
