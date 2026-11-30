# The command line holds 255 bytes: after `pkill -9 -f ` that leaves 243 for
# the name, and the rest of a longer one is cut off.
. "$PARITY_DIR/fakes.sh"
fake_pkill
event $EV_KEY $MENU $PRESSED > "$device"
fits=$(printf 'a%.0s' $(seq 243))
pressMenu2Kill "$fits"
echo "status $?"
event $EV_KEY $MENU $PRESSED > "$device"
pressMenu2Kill "${fits}bcd"
echo "status $?"
# A cut in the middle of a word the shell would have read whole.
event $EV_KEY $MENU $PRESSED > "$device"
pressMenu2Kill "$(printf 'a%.0s' $(seq 238)) 'bcdefgh'"
echo "status $?"
killed
