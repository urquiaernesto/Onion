# A failed write to stdout is not an error.
. "$PARITY_DIR/fixture.sh"
tree sd > /dev/full
echo "status $?"
