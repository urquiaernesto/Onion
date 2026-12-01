# The answer is printed up to its first NUL byte.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 pong "before%00after" pong "%00hidden"
sendUDP -r 64 FIRST | od -c
echo "status ${PIPESTATUS[0]}"
sendUDP -r 64 SECOND | od -c
echo "status ${PIPESTATUS[0]}"
served
