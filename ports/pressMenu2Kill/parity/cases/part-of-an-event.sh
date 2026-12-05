# A read that brings less than a whole event ends the program with status 0:
# here, half an event and then nothing more for now.
. "$PARITY_DIR/fakes.sh"
fake_pkill
mkfifo "$device"
pressMenu2Kill retroarch &
exec 3> "$device"
event $EV_KEY $MENU $PRESSED | head -c 8 >&3
wait $!
echo "status $?"
killed
