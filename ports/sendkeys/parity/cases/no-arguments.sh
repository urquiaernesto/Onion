# With no arguments it prints its usage on stdout and ends with status 1.
# The input device is not touched.
. "$PARITY_DIR/fakes.sh"
: > "$device"
sendkeys
echo "status $?"
sent
