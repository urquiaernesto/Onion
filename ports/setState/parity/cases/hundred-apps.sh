# A hundred apps, the most the C has room for.
. "$PARITY_DIR/device.sh"
app $(seq -f 'app-%03g' 100)
run 5 "$(nth_app 1)"
run 5 "$(nth_app 50)"
run 5 "$(nth_app 100)"
run 1 "$(nth_app 100)"
