# -r 0, or a size that is not a number, waits for no answer.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 pong - pong -
lasts 0 sendUDP -r 0 FIRST
lasts 0 sendUDP -r many SECOND
served
