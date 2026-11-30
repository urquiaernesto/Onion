# The usage has nowhere to go: the status is the same.
. "$PARITY_DIR/device.sh"
setState >&-
echo "status $?"
setState > /dev/full
echo "status $?"
setState 2 >&-
echo "status $?"
state
