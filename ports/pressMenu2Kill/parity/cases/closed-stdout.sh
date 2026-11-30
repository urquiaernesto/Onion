# Its only output is the usage, and a usage that cannot be written is not an
# error: the status is still 1.
. "$PARITY_DIR/fakes.sh"
pressMenu2Kill >&-
echo "status $?"
pressMenu2Kill > /dev/full
echo "status $?"
