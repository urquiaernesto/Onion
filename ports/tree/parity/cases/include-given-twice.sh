# The last -i with names in it replaces the ones before it, as with -e.
. "$PARITY_DIR/fixture.sh"
tree sd -i "txt png gba" -i "log" -i ""
