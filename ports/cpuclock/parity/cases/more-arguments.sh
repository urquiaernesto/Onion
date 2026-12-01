# Two arguments or more are the usage line, whatever they are.
. "$PARITY_DIR/fakes.sh"
model 354
clock_at 1200
cpufreq
after cpuclock 600 600
after cpuclock 600 --verbose x
registers
cpufreq_files
