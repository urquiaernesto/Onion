# A state that is there is replaced whole, however long it was.
. "$PARITY_DIR/device.sh"
printf '%0500d' 0 > /tmp/state.json
run 2
