# It waits on the device for as long as it takes: events that are not the
# press leave it running, and the press ends it.
. "$PARITY_DIR/fakes.sh"
fake_pkill
mkfifo "$device"
pressMenu2Kill retroarch &
# Opening the pipe returns once the program has it open too.
exec 3> "$device"
event $EV_KEY $A $PRESSED >&3
event $EV_SYN 0 0 >&3
sleep 1
if kill -0 $! 2> /dev/null; then echo "still running"; else echo "gone"; fi
killed
event $EV_KEY $MENU $PRESSED >&3
wait $!
echo "status $?"
killed
