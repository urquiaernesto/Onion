# With no input device it ends with status 0 all the same, prints nothing
# and does not make the device.
. "$PARITY_DIR/fakes.sh"
sendkeys $MENU $PRESSED
echo "status $?"
sent
ls "$(dirname "$device")"
