# The argument is read by `atoi`: blanks and a sign first, then digits up to
# the first byte that is none. Nothing that is a number is 0.
. "$PARITY_DIR/fakes.sh"
model 354
for argument in 600MHz " +600" 0600 abc "" "1e3"; do
	clock_at 1200
	echo "== [$argument]"
	after cpuclock "$argument"
done
