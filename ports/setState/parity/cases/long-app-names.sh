# The folder of an app is looked for by the first 128 bytes of its name. A
# longer name is no app, unless a folder named by those 128 bytes vouches for
# it; then it is counted, and found by its whole name.
. "$PARITY_DIR/device.sh"
name128=$(printf 'n%.0s' $(seq 128))
name129=${name128}n
other128=$(printf 'm%.0s' $(seq 128))
app "$name129" "${other128}xyz"
run 5 "$name129"
run 5 "${other128}xyz"
app "$name128"
run 5 "$(nth_app 1 '^n')"
run 5 "$(nth_app 2 '^n')"
run 5 "${other128}xyz"
