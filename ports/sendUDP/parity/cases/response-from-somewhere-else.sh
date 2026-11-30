# The answer is the next datagram that arrives, whoever sent it.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 pong "other:from another port"
sendUDP -r 64 GET_STATUS
echo "status $?"
served
