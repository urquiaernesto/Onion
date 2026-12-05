# The directory it is given may be a link to one, and is opened through it.
# The links it finds inside are still not entered.
. "$PARITY_DIR/sd.sh"
ln -s sd link
tree link
tree sd/link-to-dir
