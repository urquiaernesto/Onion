# The state is removed as `remove` does it: an empty directory goes too, one
# with something in it stays, silently.
. "$PARITY_DIR/device.sh"
mkdir /tmp/state.json
run 0
mkdir /tmp/state.json
touch /tmp/state.json/file
run 0
