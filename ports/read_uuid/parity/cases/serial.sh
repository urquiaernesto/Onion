# The serial number: the values of registers 18, 17 and 16 of bank 20, in
# that order, without their `0x`, on one line.
. "$PARITY_DIR/device.sh"
serial 0x1a2b 0x3c4d 0x5e6f
run
