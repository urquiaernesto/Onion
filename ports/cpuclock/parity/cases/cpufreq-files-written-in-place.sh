# The cpufreq files are written from their start, never emptied first, and
# never created.
. "$PARITY_DIR/fakes.sh"
model 354
clock_at 1200
cpufreq ondemandgovernor 1234567890
after cpuclock 600
cpufreq_files
