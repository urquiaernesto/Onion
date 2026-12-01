# The model is read with `%d`: blanks and a sign first, then digits up to
# the first byte that is none.
. "$PARITY_DIR/fakes.sh"
clock_at 1200
for text in $'354\n' $' \n\t+283' 0354 354abc $'354\n283' 4294967650; do
	model "$text"
	echo "== [$text]"
	after cpuclock
done
