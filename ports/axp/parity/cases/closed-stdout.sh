# Output that cannot be written is not an error: the status is what it would
# have been.
. "$PARITY_DIR/fakes.sh"
no_bus
axp >&-
echo "status $?"
axp > /dev/full
echo "status $?"
axp 10 +02 >&-
echo "status $?"
axp 10 +02 > /dev/full
echo "status $?"
