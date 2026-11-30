# A state that cannot be opened for writing: nothing happens, and it is no
# error.
. "$PARITY_DIR/device.sh"
mkdir /tmp/state.json
touch /tmp/state.json/file
run 5
ls /tmp/state.json
