# A number that is no tab: nothing is written or removed, and it is no error.
. "$PARITY_DIR/device.sh"
app app-a
echo kept > /tmp/state.json
for tab in 6 7 -1 100 2147483647 2147483648 4294967297 99999999999999999999 -2147483649 -4294967295; do
	run $tab
	run $tab app-a
done
