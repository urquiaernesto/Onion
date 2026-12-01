# Down to 600 MHz: the post divider doubles to 4 before the LPF changes.
. "$PARITY_DIR/fakes.sh"
model 354
clock_at 1200
cpufreq
after cpuclock 600
registers
cpufreq_files
