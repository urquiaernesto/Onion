# A line of riu_r is read in pieces of 254 bytes, and only the last piece
# counts: a value of 254 bytes leaves its newline alone, which goes.
. "$PARITY_DIR/device.sh"
long=$(printf '%0254d' 0)
serial "$long" "${long}abc" "${long}0x12345"
run
