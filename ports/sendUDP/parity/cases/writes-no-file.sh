# It writes no file: after a run, with what the case itself put there
# removed, the directory is empty.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 pong answer
sendUDP -r 64 GET_STATUS > /dev/null
served > /dev/null
rm server.log server.err server.ready
find . | LC_ALL=C sort
