# A failed write to stdout is not an error.
. "$PARITY_DIR/fakes.sh"
serial 0x1a2b 0x3c4d 0x5e6f
read_uuid > /dev/full
echo "status $?"
