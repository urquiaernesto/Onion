# Without a key it prints its usage on stdout and fails. The usage names the
# program as `detectKey`, whatever name it was run under.
. "$PARITY_DIR/fakes.sh"
: > "$device"
detectKey
echo "status $?"
