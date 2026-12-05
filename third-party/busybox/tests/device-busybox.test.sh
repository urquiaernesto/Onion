#!/bin/bash
# The selection rule of device-busybox.sh (--select), on made-up numbers, and
# one whole run of the script against a fake device: an ssh that runs each
# remote command in a privileged BusyBox container, whose own binary stands
# for the six variants and for the Stock firmware's /bin/busybox, with an
# init that reaps orphans as the device's does. The container's ftpd and
# telnetd ports are published on 127.0.0.1, the host the script is given. The selection's input is one line per variant: name, CPU
# time (user + sys, s), wall-clock time (s), maximum RSS (KB) and binary size
# (bytes).
#
#   bash third-party/busybox/tests/device-busybox.test.sh
#
# The whole run needs Docker (colima's VM running); DEVICE_TEST=0 skips it.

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

IMAGE=busybox:1.36@sha256:73aaf090f3d85aa34ee199857f03fa3a95c8ede2ffd4cc2cdb5b94e566b11662
FTP_PORT=42121
TELNET_PORT=42323
export FTP_PORT TELNET_PORT

# device: the fake device, a container of this test's own, and an ssh that
# reaches it, logging each remote command to calls.
device() {
	container=$(docker run -d --rm --init --privileged --platform linux/arm64 \
		-p "127.0.0.1:$FTP_PORT:$FTP_PORT" -p "127.0.0.1:$TELNET_PORT:$TELNET_PORT" \
		"$IMAGE" sleep 600)
	echo "$container" > "$SCRATCH/container"
	fake ssh << EOF
#!/bin/bash
for command; do :; done
printf '%s\n' "\$command" >> "$sandbox/calls"
exec docker exec -i $container sh -c "\$command"
EOF
	local v n=1
	for v in Os O2 O3 Os-lto O2-lto O3-lto; do
		mkdir -p "out/$v"
		docker cp "$container:/bin/busybox" "out/$v/busybox" > /dev/null
		head -c $((n * 1000)) /dev/zero >> "out/$v/busybox"
		n=$((n + 1))
	done
}

on_device() {
	docker exec "$container" sh -c "$1"
}

a_run_measures_the_six_variants_runs_the_cases_and_leaves_nothing() {
	device
	PATH=$sandbox/bin:$PATH ROUNDS=2 REPORT_DIR=$sandbox/report \
		"$RECIPE/device-busybox.sh" 127.0.0.1 out > run.log 2>&1 || fail "the run failed: $(cat run.log report/*.md)"
	report=$(cat report/*.md)
	local v
	for v in Os O2 O3 Os-lto O2-lto O3-lto; do
		assert_contains "$report" "| $v | "
	done
	assert_contains "$report" "Winner:"
	for case in rm mount-bind mount-loop ps top pgrep pkill killall ftpd telnetd stopped; do
		assert_contains "$report" "### $case: pass"
	done
	assert_eq '' "$(on_device 'ls -d /tmp/device-busybox 2> /dev/null; grep device-busybox /proc/mounts; ps | grep -e tcpsvd -e telnetd -e bbtsleep | grep -v grep')"
	# Nothing written outside /tmp/device-busybox, which is gone; --init's
	# docker-init, the reaper a real init is, is Docker's.
	assert_eq '' "$(docker diff "$container" | grep -vxE 'C /tmp|A /sbin(/docker-init)?')"
}

the_device_half_never_reads_pids_with_grep_x() {
	# The Stock firmware's 1.20.2 grep -x never matches a non-empty line, and
	# its -xF matches 1853 against 18530.
	assert_eq '' "$(grep -nE '^[^#]*grep +-[a-zA-Z]*x' "$RECIPE/device-busybox-run.sh")"
}

it "the device half never uses grep -x, which the Stock 1.20.2 never matches" the_device_half_never_reads_pids_with_grep_x

a_folder_of_the_shipped_build_alone_is_refused_for_the_all_build() {
	# build-busybox.sh's default build leaves O2 alone.
	mkdir -p out/O2
	printf 1234567 > out/O2/busybox
	status=0
	out=$("$RECIPE/device-busybox.sh" device.invalid out 2>&1) || status=$?
	assert_eq 2 "$status"
	assert_contains "$out" 'no out/Os/busybox; build-busybox.sh --all builds it'
}

it "refuses the shipped build alone and names the --all build" a_folder_of_the_shipped_build_alone_is_refused_for_the_all_build

# A cleanup while a bench still runs, as after Ctrl-C or a dropped ssh
# session: the ssh server leaves a command without a pty running.
a_cleanup_stops_a_bench_still_running_and_leaves_nothing() {
	device
	local d=/tmp/device-busybox
	on_device "mkdir -p $d/variants/Os $d/data/roms && cp /bin/busybox $d/variants/Os/busybox &&
		seq 1 2000 > $d/data/text.txt && seq 1 2000 > $d/data/numbers.txt"
	docker exec -i "$container" sh -c "cat > $d/device-busybox-run.sh" < "$RECIPE/device-busybox-run.sh"
	docker exec -d "$container" sh "$d/device-busybox-run.sh" bench 1000 Os
	local t=0
	until on_device "[ -f $d/time.out ]"; do
		t=$((t + 1))
		[ "$t" -lt 50 ] || fail 'the bench never started'
		sleep 0.1
	done
	on_device "sh $d/device-busybox-run.sh cleanup" > cleanup.log 2>&1 || fail "cleanup failed: $(cat cleanup.log)"
	assert_eq '' "$(on_device "ls -d $d 2> /dev/null; ps -o pid,args | grep $d | grep -v grep")"
}

if [ "${DEVICE_TEST:-1}" = 1 ]; then
	docker info > /dev/null 2>&1 || {
		echo "not ok - Docker is unreachable: run \`colima start\` (context colima) and run this again"
		exit 1
	}
	trap 'docker rm -f "$(cat "$SCRATCH/container" 2> /dev/null)" > /dev/null 2>&1; rm -rf "$SCRATCH"' EXIT
	it "a run measures the six variants, runs every case and leaves nothing on the device" a_run_measures_the_six_variants_runs_the_cases_and_leaves_nothing
	docker rm -f "$(cat "$SCRATCH/container")" > /dev/null 2>&1
	it "a cleanup stops a bench still running and leaves nothing on the device" a_cleanup_stops_a_bench_still_running_and_leaves_nothing
fi

finish
