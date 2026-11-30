# Runs of spaces separate names; a tab does not.
. "$PARITY_DIR/fixture.sh"
tree sd -i "  txt   gba " -e "$(printf 'logs\tSaves') App"
