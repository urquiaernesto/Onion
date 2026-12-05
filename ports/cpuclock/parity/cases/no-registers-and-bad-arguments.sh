# Without /dev/mem the usage line still comes: the registers are mapped
# first but only touched to read or set the clock.
. "$PARITY_DIR/fakes.sh"
model 354
after cpuclock 99
after cpuclock 600 600
