# Each tab of MainUI, with no app named: the list starts at its first entry
# and is taken to hold ten.
. "$PARITY_DIR/device.sh"
for tab in 1 2 3 4 5; do
	rm -f /tmp/state.json
	run $tab
done
