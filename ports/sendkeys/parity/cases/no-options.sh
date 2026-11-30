# It has no options: what looks like one is a number with no digits, or a
# negative one.
. "$PARITY_DIR/fakes.sh"
: > "$device"
sendkeys -h 1 --help -v -- 1 -1 -2
echo "status $?"
sent
