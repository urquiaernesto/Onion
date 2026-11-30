# A code with no value is the usage and status 1, however many whole pairs
# come before it: nothing is sent, not even those.
. "$PARITY_DIR/fakes.sh"
: > "$device"
sendkeys $MENU
echo "status $?"
sendkeys $MENU $PRESSED $A
echo "status $?"
sendkeys $MENU $PRESSED $A $PRESSED $START
echo "status $?"
sent
