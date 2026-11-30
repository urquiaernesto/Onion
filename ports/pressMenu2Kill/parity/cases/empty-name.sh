# An empty name is a name: `pkill -9 -f` runs with nothing after it.
. "$PARITY_DIR/fakes.sh"
fake_pkill
event $EV_KEY $MENU $PRESSED > "$device"
pressMenu2Kill ''
echo "status $?"
killed
