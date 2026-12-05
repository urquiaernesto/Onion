# Two arguments write the second to the register the first names. A write
# that fails prints nothing on stdout and ends with status 1.
. "$PARITY_DIR/fakes.sh"
no_bus
axp_run 21 0C
bus_a_file
axp_run 21 0C
bus_after
bus_a_directory
axp_run 21 0C
bus_after
