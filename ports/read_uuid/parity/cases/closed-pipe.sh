# Writing to a pipe nobody reads kills it with SIGPIPE, silently.
. "$PARITY_DIR/device.sh"
serial 0x1a2b 0x3c4d 0x5e6f
mkfifo pipe
exec 3<> pipe 4> pipe 3<&-
read_uuid >&4
