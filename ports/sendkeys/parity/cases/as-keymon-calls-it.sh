# The ways keymon calls it: one pair, pairs with a comma after the value, and
# through a path with a space after the last number.
. "$PARITY_DIR/fakes.sh"
: > "$device"
sendkeys 57 1
echo "status $?"
sent
: > "$device"
sh -c 'sendkeys 1 1, 15 1'
echo "status $?"
sent
: > "$device"
mkdir bin
ln -s "$(command -v sendkeys)" bin/sendkeys
sh -c './bin/sendkeys 97 1 28 1 28 0 97 0 '
echo "status $?"
sent
