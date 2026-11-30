# A list with no names in it changes nothing: Roms stays excluded.
. "$PARITY_DIR/sd.sh"
tree sd -e "Roms" -e "" -e "   "
