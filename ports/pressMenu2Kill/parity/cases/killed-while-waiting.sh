# The scripts that start it end it with a signal when the press never comes.
# It handles none: it dies from the signal, and nobody is killed.
. "$PARITY_DIR/fakes.sh"
fake_pkill
mkfifo "$device"
pressMenu2Kill retroarch &
exec 3> "$device"
event $EV_KEY $A $PRESSED >&3
kill -TERM $!
wait $!
echo "status $?"
killed
