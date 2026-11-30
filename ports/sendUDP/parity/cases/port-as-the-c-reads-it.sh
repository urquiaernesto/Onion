# The port is read as `atoi` reads it, and only its low 16 bits count.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 41000 pong - pong - pong - pong -
sendUDP -p " 41000th" SPACES_AND_LETTERS
echo "status $?"
sendUDP -p +41000 PLUS
echo "status $?"
sendUDP -p 106536 ABOVE_16_BITS
echo "status $?"
sendUDP -p -24536 NEGATIVE
echo "status $?"
served
