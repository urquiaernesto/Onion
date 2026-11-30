# The state is all it writes: the SD card is as it was, and nothing is
# printed.
. "$PARITY_DIR/device.sh"
app app-a app-b
find sdcard -exec ls -ld --time-style=+ {} + | LC_ALL=C sort > before
for tab in 0 1 5; do
	setState $tab app-a
done
find sdcard -exec ls -ld --time-style=+ {} + | LC_ALL=C sort > after
cmp before after && echo "the SD card is as it was"
find . -type f | LC_ALL=C sort
