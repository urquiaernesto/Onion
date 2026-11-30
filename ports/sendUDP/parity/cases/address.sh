# -h with a value names another address.
. "$PARITY_DIR/server.sh"
serve 127.0.0.2 55355 pong
sendUDP -h 127.0.0.2 QUIT
echo "status $?"
served
