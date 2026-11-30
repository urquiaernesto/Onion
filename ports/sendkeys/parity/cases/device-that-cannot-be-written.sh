# A device that cannot be opened for writing, or whose writes fail, changes
# nothing: every event is tried, nothing is printed and the status is 0.
. "$PARITY_DIR/fakes.sh"
mkdir "$device"
sendkeys $MENU $PRESSED $MENU $RELEASED
echo "status $?"
ls -A "$device"
rmdir "$device"
ln -s /dev/full "$device"
sendkeys $MENU $PRESSED $MENU $RELEASED
echo "status $?"
