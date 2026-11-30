# Each event is written as it is, 16 bytes, to whatever the device is: a
# pipe's reader gets them in order, and the program ends once they are
# written. The reader gives up after a while, so that a program that never
# opens the device fails the case and does not hang it.
. "$PARITY_DIR/fakes.sh"
mkfifo "$device"
timeout 30 cat "$device" > received &
sendkeys $MENU $PRESSED $A $REPEATED $MENU $RELEASED
echo "status $?"
wait
rm "$device"
mv received "$device"
sent
