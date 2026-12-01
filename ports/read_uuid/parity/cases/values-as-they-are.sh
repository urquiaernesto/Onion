# A value is taken as it is: no `0x` needed, any length that fits, blanks,
# carriage returns and bytes that are not text kept.
. "$PARITY_DIR/device.sh"
serial 'ab' ' c ' "$(printf 'd\r\351')"
run
serial '' '' ''
run
