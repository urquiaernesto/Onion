# A hundred pairs, which is all the C has room for, are a hundred events.
. "$PARITY_DIR/fakes.sh"
: > "$device"
pairs=()
for code in $(seq 1 100); do
	pairs+=("$code" $((code % 3)))
done
sendkeys "${pairs[@]}"
echo "status $?"
sent
