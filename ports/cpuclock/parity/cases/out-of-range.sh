# Below 100 or above 2400 MHz: the usage line, status 1, nothing written.
. "$PARITY_DIR/fakes.sh"
model 354
clock_at 1200
cpufreq
for mhz in 99 0 -600 2401 99999999999; do
	after cpuclock $mhz
done
registers
cpufreq_files
