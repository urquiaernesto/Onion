# A register with no hex digits: the C reads and writes whatever register its
# stack held, which the cases cannot see. A read or write still fails, the
# status is 1, and `+` still prints `Bit `.
. "$PARITY_DIR/fakes.sh"
bus_a_file
axp_run zz
axp_run zz 01
axp_run zz +01
axp_run + 01
axp_run - +01
bus_after
