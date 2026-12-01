# -p names another port.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 41000 pong
sendUDP -p 41000 QUIT
echo "status $?"
served
