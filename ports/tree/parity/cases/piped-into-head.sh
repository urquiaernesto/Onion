# Its output reaches a pipe in one piece when it ends, so a reader that
# stops after the first line never kills it.
. "$PARITY_DIR/fixture.sh"
tree sd | head -n 1
echo "status ${PIPESTATUS[0]}"
