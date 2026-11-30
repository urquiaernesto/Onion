# Writing to a pipe nobody reads kills it with SIGPIPE, silently.
. "$PARITY_DIR/fixture.sh"
mkfifo pipe
exec 3<> pipe 4> pipe 3<&-
tree sd >&4
