# A register for which riu_r prints no second line is an error: nothing on
# stdout, exit 1, and the registers after it are not read.
. "$PARITY_DIR/device.sh"
serial 0x1a2b 0x3c4d 0x5e6f
riu 17 'only one line\n'
run
cat riu-calls
