# A failed write to stdout is not an error.
. "$PARITY_DIR/sd.sh"
tree sd > /dev/full
echo "status $?"
