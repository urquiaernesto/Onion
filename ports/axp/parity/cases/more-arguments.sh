# Arguments past the second are ignored.
. "$PARITY_DIR/fakes.sh"
bus_a_file
axp_run 10 02 03
axp_run 10 +02 +03 extra
bus_after
