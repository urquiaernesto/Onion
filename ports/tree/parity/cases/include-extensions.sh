# -i keeps the regular files whose text after the last dot is in the list,
# case and all. Directories and the other kinds of entry are not filtered.
. "$PARITY_DIR/fixture.sh"
tree sd -i "txt png"
