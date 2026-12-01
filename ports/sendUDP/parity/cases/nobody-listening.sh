# With no answer to the ping it sends nothing and fails, after three tries
# of 100 ms each and half a second after each.
. "$PARITY_DIR/server.sh"
lasts 1800 sendUDP QUIT
lasts 1800 sendUDP -r 64 GET_STATUS
