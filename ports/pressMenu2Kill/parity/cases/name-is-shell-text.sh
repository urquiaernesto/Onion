# The name goes into a command line that a shell reads: its spaces split it
# into more arguments of `pkill`, and what the shell understands in it, the
# shell does. What the command prints comes out of the program's stdout.
. "$PARITY_DIR/fakes.sh"
fake_pkill
event $EV_KEY $MENU $PRESSED > "$device"
pressMenu2Kill 'retro  arch "two words" $HOME_OF_NOTHING; echo "run by $0"'
echo "status $?"
killed
