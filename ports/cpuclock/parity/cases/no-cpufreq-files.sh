# Without the cpufreq files it sets the clock all the same.
. "$PARITY_DIR/fakes.sh"
model 354
clock_at 1200
after cpuclock 600
registers
cpufreq_files
