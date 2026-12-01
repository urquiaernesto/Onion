# Every example of readme_axp.txt but the first, which no-arguments covers.
. "$PARITY_DIR/fakes.sh"
bus_a_file
axp_run 00
axp_run 01
axp_run B9
axp_run 21 0C
axp_run 10 +02
axp_run 12 +80
bus_after
