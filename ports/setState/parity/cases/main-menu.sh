# 0 is the main menu: the state file is removed, and it is no error when
# there is none.
. "$PARITY_DIR/device.sh"
echo '{"list":[]}' > /tmp/state.json
run 0
run 0
