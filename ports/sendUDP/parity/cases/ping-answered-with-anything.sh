# Any datagram answers the ping: an empty one, one longer than a version,
# one that comes from somewhere else.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 "" - "a-version-string-much-longer-than-thirty-two-bytes" - other:pong -
sendUDP FIRST
echo "status $?"
sendUDP SECOND
echo "status $?"
sendUDP THIRD
echo "status $?"
served
