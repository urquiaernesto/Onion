# A list with no names in it changes nothing: Roms stays excluded.
. "$PARITY_DIR/fixture.sh"
tree sd -e "Roms" -e "" -e "   "
