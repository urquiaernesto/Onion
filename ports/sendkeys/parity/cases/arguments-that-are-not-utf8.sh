# The arguments are bytes and need not be UTF-8.
. "$PARITY_DIR/fakes.sh"
: > "$device"
sendkeys "$(printf '57\351')" "$(printf '1\377\376')" "$(printf '\351')" "$(printf '\300\200')"
echo "status $?"
sent
