# Each register that prints nothing is an error, the first and the last too.
. "$PARITY_DIR/device.sh"
serial 0x1a2b 0x3c4d 0x5e6f
riu 18 ''
run
serial 0x1a2b 0x3c4d 0x5e6f
riu 16 ''
run
