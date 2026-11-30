# Names are bytes: an app whose name is not UTF-8 has its place like any
# other.
. "$PARITY_DIR/device.sh"
app app-a "$(printf 'app-\361and\372')" app-c
for place in 1 2 3; do
	run 5 "$(nth_app $place)"
done
