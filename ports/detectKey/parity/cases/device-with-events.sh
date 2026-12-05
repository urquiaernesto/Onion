# It never reads the device: events waiting in it, here a press of MENU as
# the 16 bytes of a `struct input_event`, are not the state of the keys.
. "$PARITY_DIR/fakes.sh"
printf '\0\0\0\0\0\0\0\0\1\0\1\0\1\0\0\0' > "$device"
pressed 1
echo "the device holds $(wc -c < "$device") bytes"
