# The name is bytes and need not be UTF-8.
. "$PARITY_DIR/fakes.sh"
fake_pkill
event $EV_KEY $MENU $PRESSED > "$device"
pressMenu2Kill $'caf\xe9-\xff\xfe'
echo "status $?"
killed
