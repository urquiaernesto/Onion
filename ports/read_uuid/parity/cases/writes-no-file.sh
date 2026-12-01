# It writes no file of its own.
. "$PARITY_DIR/device.sh"
serial 0x1a2b 0x3c4d 0x5e6f
run > /dev/null
find . -type f | LC_ALL=C sort
