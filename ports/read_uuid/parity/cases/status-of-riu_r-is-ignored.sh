# riu_r failing does not matter, only what it prints.
. "$PARITY_DIR/device.sh"
serial 0x1a2b 0x3c4d 0x5e6f
echo 'exit 3' >> /config/riu_r
run
