# An option takes the argument after it as its value, whatever it looks
# like, and what looks like an option anywhere else is the message.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 41000 pong - pong - pong -
sendUDP -p 41000 --help
echo "status $?"
sendUDP --help -p 41000
echo "status $?"
sendUDP -r -p -p 41000 -x
echo "status $?"
served
