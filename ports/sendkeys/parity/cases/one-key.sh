# A code and a value are one event of type EV_KEY, written to the input
# device as its 16 bytes. Nothing follows it: no SYN_REPORT. The program
# prints nothing, ends with status 0 and writes no other file.
. "$PARITY_DIR/fakes.sh"
: > "$device"
sendkeys $MENU $PRESSED
echo "status $?"
sent
echo "the device has $(wc -c < "$device") bytes"
echo "everything there is:"
find . | LC_ALL=C sort
