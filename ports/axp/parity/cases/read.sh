# One argument reads that register. A read that fails prints nothing on
# stdout and ends with status 1, whatever is at the bus's path.
. "$PARITY_DIR/fakes.sh"
no_bus
axp_run 00
bus_a_file
axp_run B9
bus_after
bus_a_directory
axp_run 01
bus_after
