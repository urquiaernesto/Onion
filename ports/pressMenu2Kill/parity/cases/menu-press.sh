# A press of MENU runs `pkill -9 -f` with the name it was given and ends the
# program with status 0. It prints nothing and writes no file.
. "$PARITY_DIR/fakes.sh"
fake_pkill
event $EV_KEY $MENU $PRESSED > "$device"
pressMenu2Kill retroarch
echo "status $?"
killed
echo "everything there is:"
find . | LC_ALL=C sort
