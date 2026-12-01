# An answer longer than -r is cut to that many bytes, and one of exactly
# that many is whole.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 pong 0123456789 pong 0123
sendUDP -r 4 FIRST
echo "status $?"
sendUDP -r 4 SECOND
echo "status $?"
served
