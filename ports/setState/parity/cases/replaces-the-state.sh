# A state that is there is replaced whole, however long it was.
. "$PARITY_DIR/fakes.sh"
printf '%0500d' 0 > /tmp/state.json
run 2
