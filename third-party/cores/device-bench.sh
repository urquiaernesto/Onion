#!/bin/sh
# Measures variants of a Core on the device, unattended. Runs on the device
# (BusyBox sh). Started over ssh with nohup, so a dropped link does not stop it:
#
#   nohup sh /mnt/SDCARD/cores-bench/device-bench.sh > /mnt/SDCARD/cores-bench/bench.log 2>&1 &
#
# The folder it lives in (BENCH) holds, as bench-kit.sh lays it out on the Mac:
#   variants/<X>/<core>_libretro.so   one folder per variant, loaded with -L;
#                                     the installed Core is never touched
#   matrix.txt                        one line per game:
#                                     <game> <frames> <content> <state or ->
#                                     with paths relative to BENCH
#   bench.cfg                         appended to RetroArch's configuration
#   cpuclock.txt                      1200: RetroArch reads it from its working
#                                     directory when the Core's config folder
#                                     has none
# It writes results.csv, one row per run, shots/<run>.png (the last frame),
# logs/<run>.log, soc.txt, and the file `finished` at the end. ROUNDS rounds (default 5) run every variant on
# every game; each round starts the order of the variants one further along,
# and the first round is a warm-up the report leaves out.
#
# MainUI is stopped (SIGSTOP) for the whole matrix and resumed at the end, so
# it neither draws nor takes CPU time; nothing else on the device is changed.

# state_of <log>: loaded or failed, whether the savestate a game started from
# (-e1) reached the Core, from RetroArch's log; a refused savestate would
# otherwise measure the boot. The load is queued first ("Loading entry state
# from ... succeeded" says only that) and read later: it loaded when the log
# has `Loading state "..."` and no `Failed to load state`. bench.cfg keeps
# RetroArch's messages in English. The tests run it as
# `device-bench.sh --state <log>`.
state_of() {
	if grep -q '\[State\] Loading state "' "$1" && ! grep -q 'Failed to load state' "$1"; then
		echo loaded
	else
		echo failed
	fi
}

if [ "${1:-}" = --state ]; then
	state_of "$2"
	exit 0
fi

BENCH=$(cd "$(dirname "$0")" && pwd)
RA=/mnt/SDCARD/RetroArch
# The libraries Onion's runtime.sh exports; it preloads the audio shim
# libpadsp.so into RetroArch alone, as the run below does.
export LD_LIBRARY_PATH=/lib:/config/lib:/mnt/SDCARD/miyoo/lib:/mnt/SDCARD/.tmp_update/lib:/mnt/SDCARD/.tmp_update/lib/parasyte
ROUNDS=${ROUNDS:-5}
# A run still going after RUN_LIMIT seconds is stopped and recorded with
# exit 124, so one hung RetroArch cannot hold the matrix and MainUI.
RUN_LIMIT=${RUN_LIMIT:-600}
for so in "$BENCH"/variants/A/*_libretro.so; do core=$(basename "$so" _libretro.so); done

cd "$BENCH" || exit 1
mkdir -p shots logs run/states run/saves
rm -f finished

if pidof retroarch > /dev/null; then
	echo "RetroArch is running: close the game first" >&2
	exit 1
fi

# The read-only check of whether the SoC is an SSD202D (#104).
{
	echo '## /proc/device-tree/model, compatible'
	cat /proc/device-tree/model /proc/device-tree/compatible 2>&1 | tr '\0' '\n'
	echo '## /sys/devices/system/cpu/cpu0/cache'
	ls -R /sys/devices/system/cpu/cpu0/cache/ 2>&1
	for f in /sys/devices/system/cpu/cpu0/cache/index*/size /sys/devices/system/cpu/cpu0/cache/index*/type; do
		[ -f "$f" ] && echo "$f: $(cat "$f")"
	done
	echo '## dmesg cache, l2'
	dmesg | grep -i 'cache\|l2'
	echo '## /proc/cpuinfo'
	cat /proc/cpuinfo
} > soc.txt 2>&1

# A cpuclock.txt in the Core's own config folder would win over ours.
for dir in /mnt/SDCARD/Saves/CurrentProfile/config/*/; do
	[ -f "$dir/cpuclock.txt" ] && echo "note: $dir/cpuclock.txt exists: $(cat "$dir/cpuclock.txt")" >> soc.txt
done

mainui=$(pidof MainUI)
[ -z "$mainui" ] || kill -STOP "$mainui"
trap 'killall retroarch 2> /dev/null; [ -z "$mainui" ] || kill -CONT "$mainui"' EXIT
trap 'exit 1' INT TERM

variants=$(ls variants)
count=$(echo "$variants" | wc -w)

# mhz: the clock RetroArch-patch says it set ("[CPU]: Set clock"), or empty.
# state: state_of the run's log, when the game starts from a savestate.
echo 'run,round,variant,game,exit,wall_cs,cpu_ticks,peak_kb,mhz,shot,state' > results.csv
run=0
round=1
while [ "$round" -le "$ROUNDS" ]; do
	# This round's order: the variants rotated by round - 1.
	shift_by=$(((round - 1) % count))
	order=$(echo "$variants" | awk -v s="$shift_by" -v n="$count" \
		'{ v[NR - 1] = $0 } END { for (i = 0; i < n; i++) print v[(i + s) % n] }')
	while read -r game frames content state; do
		case $game in '' | '#'*) continue ;; esac
		for variant in $order; do
			run=$((run + 1))
			id=$(printf '%03d' $run)-$variant-$game
			rm -rf run/states/* run/saves/* run/limit
			entry=
			if [ "$state" != - ]; then
				cp "$state" "run/states/$(basename "${content%.*}").state1"
				entry=-e1
			fi
			# The subshell times RetroArch and reaps it, so its own stat then
			# carries RetroArch's CPU time (cutime + cstime, fields 16 and 17).
			# Its arguments: RetroArch's folder, BENCH, the Core, the frames,
			# the screenshot, -e1 or nothing, the content, the log.
			sh -c 'cut -d" " -f1 /proc/uptime > "$1/run/start"
				HOME=$0 LD_PRELOAD=/mnt/SDCARD/miyoo/lib/libpadsp.so "$0/retroarch" -v --appendconfig "$1/bench.cfg" -L "$2" \
				--max-frames="$3" --max-frames-ss --max-frames-ss-path="$4" $5 "$6" > "$7" 2>&1
				echo $? > "$1/run/exit"
				cut -d" " -f1 /proc/uptime > "$1/run/end"
				cat /proc/$$/stat > "$1/run/stat"' \
				"$RA" "$BENCH" "$BENCH/variants/$variant/${core}_libretro.so" "$frames" \
				"$BENCH/shots/$id.png" "$entry" "$BENCH/$content" "$BENCH/logs/$id.log" < /dev/null &
			wrapper=$!
			peak=0 waited=0
			while kill -0 $wrapper 2> /dev/null; do
				pid=$(pidof retroarch)
				if [ -n "$pid" ]; then
					hwm=$(awk '/^VmHWM/ { print $2 }' "/proc/$pid/status" 2> /dev/null)
					[ -n "$hwm" ] && [ "$hwm" -gt "$peak" ] && peak=$hwm
				fi
				if [ "$waited" -ge "$RUN_LIMIT" ]; then
					killall retroarch 2> /dev/null
					echo 124 > run/limit
				fi
				sleep 1
				waited=$((waited + 1))
			done
			wait $wrapper
			if [ -f run/limit ]; then
				mv run/limit run/exit
			fi
			mhz=$(sed -n 's/.*\[CPU\]: Set clock: \([0-9]*\) MHz.*/\1/p' "logs/$id.log" | tail -1)
			wall=$(awk 'NR == FNR { s = $1; next } { printf "%d", ($1 - s) * 100 }' run/start run/end)
			ticks=$(awk '{ print $16 + $17 }' run/stat)
			loaded=-
			[ -z "$entry" ] || loaded=$(state_of "logs/$id.log")
			echo "$run,$round,$variant,$game,$(cat run/exit),$wall,$ticks,$peak,$mhz,shots/$id.png,$loaded" >> results.csv
		done
	done < matrix.txt
	round=$((round + 1))
done
# The sign for whoever collects the results that the matrix is complete.
touch finished
