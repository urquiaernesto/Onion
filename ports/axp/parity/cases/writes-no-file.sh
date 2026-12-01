# It makes no file, where it runs or at the bus's path, and leaves stdin
# alone.
. "$PARITY_DIR/fakes.sh"
no_bus
axp > /dev/null
axp 21 > /dev/null
axp 21 0C > /dev/null
axp 10 +02 > /dev/null
echo "here: $(ls -A)"
bus_after
echo "stdin" | { axp 21 > /dev/null; cat; }
