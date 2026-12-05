# Writing to a pipe nobody reads kills it with SIGPIPE, silently.
. "$PARITY_DIR/fakes.sh"
no_bus
mkfifo pipe
exec 3<> pipe 4> pipe 3<&-
axp >&4
