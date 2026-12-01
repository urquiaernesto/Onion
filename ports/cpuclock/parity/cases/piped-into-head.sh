# Its output reaches a pipe.
. "$PARITY_DIR/fakes.sh"
model 354
clock_at 1200
cpuclock 600 | head -c 100
