# A code keeps its low 16 bits, and a value is a signed number of 32: one
# too large or too small is the largest or the smallest there is, and so is
# the number a code is cut from.
. "$PARITY_DIR/fakes.sh"
: > "$device"
sendkeys 65535 3 65536 -1 65537 2147483647 -1 -2147483648 70000 2147483648 \
	2147483648 99999999999999999999 -2147483649 -99999999999999999999 4294967297 4294967297
echo "status $?"
sent
