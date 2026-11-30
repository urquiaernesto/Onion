# With no argument it prints its usage on stdout and leaves the state alone.
. "$PARITY_DIR/device.sh"
echo kept > /tmp/state.json
setState
status=$?
state
exit $status
