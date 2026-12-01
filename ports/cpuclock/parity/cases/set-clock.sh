# A clock in MHz: the cpufreq files first, then the PLL, then the clock it
# reads back. 1200 MHz keeps the post divider of 2.
. "$PARITY_DIR/fakes.sh"
model 354
clock_at 600
register 0x232 3
cpufreq
after cpuclock 1200
registers
cpufreq_files
