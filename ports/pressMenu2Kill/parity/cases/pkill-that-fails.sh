# How the command ends does not matter: the status is 0 when `pkill` found
# nobody, and when the shell found no `pkill` to run.
. "$PARITY_DIR/fakes.sh"
fake_pkill 1
event $EV_KEY $MENU $PRESSED > "$device"
pressMenu2Kill retroarch
echo "status $?"
fake_pkill 127
pressMenu2Kill retroarch
echo "status $?"
killed
