# Writing the answer to a pipe nobody reads kills it with SIGPIPE, silently.
. "$PARITY_DIR/server.sh"
serve 127.0.0.1 55355 pong answer
mkfifo pipe
exec 3<> pipe 4> pipe 3<&-
sendUDP -r 64 GET_STATUS >&4
