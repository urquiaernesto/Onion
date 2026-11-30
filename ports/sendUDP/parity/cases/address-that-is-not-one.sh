# The address has to be four numbers with dots. A name is not looked up.
# Each run fails after three tries, half a second after each, and sends
# nothing.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 pong - pong -
lasts 1500 sendUDP -h localhost QUIT
lasts 1500 sendUDP -h 127.1 QUIT
lasts 1500 sendUDP -h 127.0.0.01 QUIT
lasts 1500 sendUDP -h "" QUIT
lasts 1500 sendUDP -h "127.0.0.1 " QUIT
served
