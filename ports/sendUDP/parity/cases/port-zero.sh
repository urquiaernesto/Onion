# A port that is not a number, or too far below zero for `atoi`, is port 0,
# where no ping can be sent: it fails after three tries, half a second after
# each.
. "$PARITY_DIR/server.sh"
lasts 1500 sendUDP -p none QUIT
lasts 1500 sendUDP -p -99999999999 QUIT
