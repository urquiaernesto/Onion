# The message is sent as its bytes: spaces, and bytes that are not UTF-8.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 pong - pong -
sendUDP "LOAD_STATE_SLOT 3"
echo "status $?"
sendUDP "$(printf 'caf\303\251 \377\376')"
echo "status $?"
served
