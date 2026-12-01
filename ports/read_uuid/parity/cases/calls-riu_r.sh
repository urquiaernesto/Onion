# riu_r is asked for each register once, in that order, and for nothing else.
. "$PARITY_DIR/device.sh"
serial 0x0001 0x0002 0x0003
run
cat riu-calls
