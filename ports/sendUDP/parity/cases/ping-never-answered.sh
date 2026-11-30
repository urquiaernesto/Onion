# A server that does not answer the ping gets three of them and never the
# message.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355
lasts 1800 sendUDP QUIT
served
