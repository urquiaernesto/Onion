# The last value of an option and the last message are the ones used.
. "$PARITY_DIR/server.sh"
serve 127.0.0.3 41001 pong answer
sendUDP -h 127.0.0.2 -p 41000 -r 0 FIRST -r 64 -p 41001 SECOND -h 127.0.0.3
echo "status $?"
served
