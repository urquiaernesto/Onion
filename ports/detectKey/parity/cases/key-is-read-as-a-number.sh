# The key is read the way `atoi` reads: blanks, a sign, then digits up to the
# first byte that is not one, and 0 when there are none. Every key from 0 to
# 767 has a place in the state of the keys.
. "$PARITY_DIR/fakes.sh"
: > "$device"
pressed 0
pressed 767
pressed 001
pressed +1
pressed ' 	1'
pressed 1abc
pressed 1.9
pressed abc
pressed ''
pressed -
pressed $'\xff\xfe'
