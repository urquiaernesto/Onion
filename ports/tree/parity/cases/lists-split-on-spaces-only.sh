# Runs of spaces separate names; a tab does not.
. "$PARITY_DIR/sd.sh"
tree sd -i "  txt   gba " -e "$(printf 'logs\tSaves') App"
