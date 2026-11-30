# It only reads. Every file of the directory is empty, and after a listing
# with every option they still are, with nothing new beside them.
. "$PARITY_DIR/sd.sh"
tree sd -e "logs" -i "txt png" > /dev/null
echo "files with something in them:"
find . -type f ! -size 0
echo "everything there is:"
find . | LC_ALL=C sort
