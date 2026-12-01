# The value is read the same way as the register. Only a `+` as its first
# byte changes what is printed: `Bit `. A value past a byte, negative, or
# with no hex digits at all is complained about on stderr, and written all
# the same; here every write fails, so the status is 1.
. "$PARITY_DIR/fakes.sh"
bus_a_file
for value in 0C 0x0c " 0C" 1ff -1 ffffffffff zz "" + - +zz +1ff " +02" "+ 02" "0x"; do
	echo "value '$value'"
	axp_run 10 "$value"
done
bus_after
