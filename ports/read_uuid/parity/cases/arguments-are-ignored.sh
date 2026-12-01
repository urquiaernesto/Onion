# It takes no arguments: whatever it is given, it reads the registers.
. "$PARITY_DIR/device.sh"
serial 0x1a2b 0x3c4d 0x5e6f
run --help
run -x "two words" 18
