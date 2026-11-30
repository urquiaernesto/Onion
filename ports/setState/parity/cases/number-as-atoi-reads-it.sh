# The tab is read as `atoi` reads it: blanks, a sign, then digits up to the
# first byte that is none. No digits is 0, the main menu.
. "$PARITY_DIR/device.sh"
for tab in " 3" "+2" "5abc" "1.9" "$(printf '\t\n\v\f\r 4')" "04" "0x5" "-0" "abc" "" "+" "- 3" "++3" "3 4"; do
	echo kept > /tmp/state.json
	printf '%q: ' "$tab"
	run "$tab"
done
