# The app counts only when it is the last argument: with anything after it,
# the apps are not looked at.
. "$PARITY_DIR/device.sh"
app app-a app-b app-c
run 5 "$(nth_app 3)" extra
run 5 "$(nth_app 3)" extra more
run 0 "$(nth_app 3)" extra
