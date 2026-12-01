# An empty datagram is an answer: an empty line.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 pong ""
sendUDP -r 64 GET_STATUS
echo "status $?"
served
