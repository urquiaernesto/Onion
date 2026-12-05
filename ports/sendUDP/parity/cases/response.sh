# -r waits for an answer of up to that many bytes and prints it with a
# newline after it.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 pong "GET_STATUS PLAYING gba,zelda,crc32=1a2b3c4d"
sendUDP -r 128 GET_STATUS
echo "status $?"
served
