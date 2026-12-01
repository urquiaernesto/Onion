# The way runtime.sh and shutdown use it: inside $( ), which drops the
# newline at its end.
. "$PARITY_DIR/device.sh"
serial 0x1a2b 0x3c4d 0x5e6f
device_uuid=$(read_uuid)
echo "[$device_uuid]"
echo "/mnt/SDCARD/.tmp_update/config/system/$device_uuid.json"
