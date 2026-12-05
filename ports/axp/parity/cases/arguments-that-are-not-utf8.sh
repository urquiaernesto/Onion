# The arguments are bytes and need not be UTF-8.
. "$PARITY_DIR/fakes.sh"
bus_a_file
axp_run "$(printf '21\351')"
axp_run "$(printf '21\351')" "$(printf '+0c\377')"
axp_run "$(printf '\351')" "$(printf '\300\200')"
bus_after
