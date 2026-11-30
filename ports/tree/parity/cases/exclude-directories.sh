# -e leaves out the directories with those names at any depth, and never a
# file: Saves/logs stays.
. "$PARITY_DIR/fixture.sh"
tree sd -e "logs .tmp_update"
