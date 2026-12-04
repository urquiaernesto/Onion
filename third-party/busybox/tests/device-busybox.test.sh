#!/bin/bash
# The selection rule of device-busybox.sh (--select), on made-up numbers. Its
# input is one line per variant: name, CPU time (user + sys, s), wall-clock
# time (s), maximum RSS (KB) and binary size (bytes).
#
#   bash third-party/busybox/tests/device-busybox.test.sh

. "$(dirname "$0")/lib.sh"

select_from() {
	cat > numbers.txt
	"$RECIPE/device-busybox.sh" --select numbers.txt
}

the_least_cpu_time_wins_when_no_other_is_within_3_percent() {
	assert_eq 'O2 least CPU time' "$(select_from << 'EOF2'
Os 1.20 1.50 900 700000
O2 1.00 1.30 950 800000
O3 1.04 1.20 800 900000
EOF2
)"
}

it "the least CPU time wins when no other is within 3 %" the_least_cpu_time_wins_when_no_other_is_within_3_percent

within_3_percent_the_least_maximum_rss_wins() {
	assert_eq 'O3 least maximum RSS within 3 % of the least CPU time' "$(select_from << 'EOF2'
Os 1.20 1.50 900 700000
O2 1.00 1.30 950 800000
O3 1.03 1.20 800 900000
EOF2
)"
}

it "within 3 % of the least CPU time, the least maximum RSS wins" within_3_percent_the_least_maximum_rss_wins

just_past_3_percent_the_least_cpu_time_still_wins() {
	assert_eq 'Os least CPU time' "$(select_from << 'EOF2'
Os 2.000 2.10 990 700000
O2 2.061 2.00 500 600000
EOF2
)"
}

it "a variant 3.05 % slower is out of the band, whatever its RSS" just_past_3_percent_the_least_cpu_time_still_wins

the_band_is_measured_from_the_least_cpu_time() {
	assert_eq 'O2 least maximum RSS within 3 % of the least CPU time' "$(select_from << 'EOF2'
Os 1.000 1.10 900 700000
O2 1.025 1.10 800 700000
O3 1.050 1.10 100 700000
EOF2
)"
}

it "the band runs from the least CPU time, not from one variant to the next" the_band_is_measured_from_the_least_cpu_time

with_the_same_maximum_rss_the_smallest_binary_wins() {
	assert_eq 'O2-lto smallest binary, CPU time within 3 % and maximum RSS tied' "$(select_from << 'EOF2'
O2 1.00 1.00 800 820000
O2-lto 1.02 1.00 800 790000
O3 1.01 1.00 800 900000
Os 1.50 1.00 700 600000
EOF2
)"
}

it "within 3 % and with the same maximum RSS, the smallest binary wins" with_the_same_maximum_rss_the_smallest_binary_wins

finish
