# A value that starts with `+` is or-ed into what the register holds: the
# program reads it first, prints `Bit ` and writes. Here the read and the
# write fail: what is printed is `Bit ` alone, and the status is 1.
. "$PARITY_DIR/fakes.sh"
no_bus
axp_run 10 +02
bus_a_file
axp_run 12 +80
bus_after
bus_a_directory
axp_run 10 +02
bus_after
