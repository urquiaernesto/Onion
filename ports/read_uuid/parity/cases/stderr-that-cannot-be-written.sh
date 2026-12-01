# A failed write to stderr changes nothing either.
. "$PARITY_DIR/device.sh"
serial 0x1a2b 0x3c4d 0x5e6f
read_uuid 2> /dev/full
echo "status $?"
rm /config/riu_r
read_uuid 2> /dev/full
echo "status $?"
