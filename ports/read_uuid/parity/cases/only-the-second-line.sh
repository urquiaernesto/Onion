# Of what riu_r prints, only the second line counts.
. "$PARITY_DIR/device.sh"
riu 18 'first\n0x1111\nthird\n0x9999\n'
riu 17 'first\n0x2222'
riu 16 '\n0x3333\n\n'
run
