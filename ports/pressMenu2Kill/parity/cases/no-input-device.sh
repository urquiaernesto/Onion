# With no input device it ends at once with status 0, and nobody is killed.
. "$PARITY_DIR/fakes.sh"
fake_pkill
pressMenu2Kill retroarch
echo "status $?"
killed
