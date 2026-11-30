# A failed write to stderr changes nothing.
. "$PARITY_DIR/server.sh"
sendUDP 2> /dev/full
echo "status $?"
sendUDP -p none QUIT 2> /dev/full
echo "status $?"
sendUDP -r -1 QUIT 2>&-
echo "status $?"
