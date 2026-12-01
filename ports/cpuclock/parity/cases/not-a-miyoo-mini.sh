# Any model but 283 and 354: a line, status 1, and the registers are not
# touched.
. "$PARITY_DIR/fakes.sh"
clock_at 1200
cpufreq
for text in 285 0 "" Miyoo 3540 -354; do
	model "$text"
	echo "== [$text]"
	after cpuclock
	after cpuclock 600
done
registers
cpufreq_files
