# An option that is the last argument is ignored.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 pong - pong - pong -
sendUDP FIRST -p
echo "status $?"
sendUDP SECOND -h
echo "status $?"
sendUDP THIRD -r
echo "status $?"
served
