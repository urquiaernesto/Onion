# Without /config/riu_r there is nothing to read: exit 1, nothing on stdout.
. "$PARITY_DIR/fakes.sh"
rm /config/riu_r
run
rm -rf /config
run
