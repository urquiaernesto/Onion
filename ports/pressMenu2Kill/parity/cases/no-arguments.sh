# Without a program name it prints its usage on stdout, with the name it was
# run under, and fails. It does not get as far as the input device.
. "$PARITY_DIR/fakes.sh"
fake_pkill
event $EV_KEY $MENU $PRESSED > "$device"
pressMenu2Kill > out
echo "status $?"
# The harness runs the program by its whole path, which is one for the C and
# another for the Port: the folder is left out of what is compared.
sed 's|^Usage: .*/pressMenu2Kill |Usage: <folder>/pressMenu2Kill |' out
killed
