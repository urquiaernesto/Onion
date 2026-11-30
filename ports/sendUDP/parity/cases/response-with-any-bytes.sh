# The answer is printed as it came, UTF-8 or not, with its own newlines.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 pong "one%0atwo%0a%ff%fe caf%c3%a9"
sendUDP -r 64 GET_STATUS | od -c
echo "status ${PIPESTATUS[0]}"
served
