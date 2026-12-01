# A port too large for `atoi` is the largest number it can give, whose low
# 16 bits are port 65535.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 65535 pong
sendUDP -p 99999999999 QUIT
echo "status $?"
served
