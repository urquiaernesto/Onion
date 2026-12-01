# A bus that opens but refuses every transfer is the same: every register is
# `--`, and nothing is written to it.
. "$PARITY_DIR/fakes.sh"
bus_a_file
axp_run
bus_after
