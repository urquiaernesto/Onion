# A negative -r is a size no memory can hold: it fails before anything is
# sent.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 pong
sendUDP -r -1 GET_STATUS
echo "status $?"
served
