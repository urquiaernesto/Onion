# Every `0x` goes, wherever it is in the value, and nothing else does.
. "$PARITY_DIR/device.sh"
serial '0x1 0x2' '00x1x' 'a0xb'
run
serial '0X12' 'x' '0'
run
