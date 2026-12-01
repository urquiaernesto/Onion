# A /tmp/deviceModel that cannot be read is no model either.
. "$PARITY_DIR/fakes.sh"
mkdir "$model_file"
clock_at 1200
after cpuclock
