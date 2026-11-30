# Its only output is the usage, and a usage that cannot be written is not an
# error: the status is still 1.
. "$PARITY_DIR/fakes.sh"
detectKey >&-
echo "status $?"
detectKey > /dev/full
echo "status $?"
