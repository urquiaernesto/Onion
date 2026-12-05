# With no arguments it prints its usage and every register of the chip, 16 to
# a line: `--` for each one it cannot read. Here none can be read. Status 0.
. "$PARITY_DIR/fakes.sh"
no_bus
axp_run
bus_after
