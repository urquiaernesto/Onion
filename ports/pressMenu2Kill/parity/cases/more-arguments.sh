# Only the first argument is used.
. "$PARITY_DIR/fakes.sh"
fake_pkill
event $EV_KEY $MENU $PRESSED > "$device"
pressMenu2Kill retroarch st -x
echo "status $?"
killed
