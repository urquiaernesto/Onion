# Each try starts over with a new ping: when the second is answered, the
# message goes out.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 - pong - - pong answer
lasts 600 sendUDP QUIT
lasts 600 sendUDP -r 64 GET_STATUS
served
