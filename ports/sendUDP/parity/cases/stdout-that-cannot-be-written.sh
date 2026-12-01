# A failed write of the answer is not an error.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 pong answer pong answer
sendUDP -r 64 FIRST > /dev/full
echo "status $?"
sendUDP -r 64 SECOND >&-
echo "status $?"
served
