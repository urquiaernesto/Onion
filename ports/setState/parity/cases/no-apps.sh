# No app installed, and no App folder at all: a list of none.
. "$PARITY_DIR/device.sh"
run 5 anything
rmdir sdcard/App
run 5 anything
run 3 anything
rm /mnt/SDCARD
run 5 anything
