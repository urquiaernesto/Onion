# A device that refuses the question about its keys is a device with no key
# held: status 1, for MENU and for the other buttons. It prints nothing and
# writes no file.
. "$PARITY_DIR/fakes.sh"
: > "$device"
pressed 1
pressed 57
pressed 116
echo "everything there is:"
find . | LC_ALL=C sort
echo "the device holds $(wc -c < "$device") bytes"
