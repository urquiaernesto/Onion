# The keys from -7 to -1 land on the first byte of the state with no bit to
# look at: never pressed.
. "$PARITY_DIR/fakes.sh"
: > "$device"
pressed -1
pressed -7
