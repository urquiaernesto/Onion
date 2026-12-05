#!/bin/bash
# Measures the six BusyBox variants on the Miyoo Mini Plus, picks the winner,
# and runs the functional cases with it.
#
#   device-busybox.sh <device host> [<variants folder>]
#
# The variants folder holds <variant>/busybox for Os, O2, O3, Os-lto, O2-lto
# and O3-lto (default build/out next to this script, where
# `build-busybox.sh --all` leaves them; its default build makes O2 alone).
# Logs in as root with an empty password. Copies the variants,
# device-busybox-run.sh and test data (about 1 MB) to /tmp/device-busybox on
# the device, and writes nothing else there. ROUNDS rounds (default 5) run the
# battery (sed, grep, awk, find, sort and cut, in the forms of Onion's
# scripts) with every variant, each command under the variant's own
# `time -v`, each round starting the order one variant further along. Per
# variant: the median over the rounds of the battery's CPU time (user + sys)
# and wall-clock time, the largest maximum RSS of any command, and the
# binary's size. The winner (pick, below) then runs the functional cases: rm,
# mount (bind and loop), ps and top against the Stock firmware's
# /bin/busybox, pgrep, pkill and killall on processes the script starts, and
# ftpd under tcpsvd on FTP_PORT (default 42121) and telnetd on TELNET_PORT
# (default 42323), both reached from here with nc, then stopped.
#
# Whatever happens, at the end it kills what it started, unmounts what it
# mounted, removes /tmp/device-busybox and checks that nothing of it is left.
# The report is REPORT_DIR (default build/device next to this script)
# /report-<time>.md, with the raw measurements beside it. Exits non-zero when
# no variant passed the battery, a case failed or anything was left.
#
#   device-busybox.sh --select <numbers>
#
# prints the winner of the lines in <numbers> and the rule that decided it.

set -euo pipefail

here=$(dirname "$0")
here=$(cd "$here" && pwd)

# pick <numbers>: the winner, its name then the rule that decided it, from
# one line per variant: name, CPU time (user + sys), wall-clock time, maximum
# RSS, binary size. The least CPU time wins; of the variants within 3 % of
# it, the least maximum RSS; of those with that RSS, the smallest binary.
# Variants still tied go by their order in the file.
pick() {
	awk '
		{ name[NR] = $1; cpu[NR] = $2; rss[NR] = $4; size[NR] = $5 }
		NR == 1 || $2 < least { least = $2; lead = NR }
		END {
			if (!NR) exit 1
			for (i = 1; i <= NR; i++) if (cpu[i] <= least * 1.03 + 1e-9) band[++n] = i
			if (n == 1) { print name[lead] " least CPU time"; exit }
			for (j = 1; j <= n; j++) if (j == 1 || rss[band[j]] < low) low = rss[band[j]]
			for (j = 1; j <= n; j++) if (rss[band[j]] == low) tied[++m] = band[j]
			if (m == 1) { print name[tied[1]] " least maximum RSS within 3 % of the least CPU time"; exit }
			best = tied[1]
			for (k = 2; k <= m; k++) if (size[tied[k]] < size[best]) best = tied[k]
			print name[best] " smallest binary, CPU time within 3 % and maximum RSS tied"
		}' "$1"
}

# summary <measurements> <variants folder>: one line per variant that ran
# the whole battery with every command exiting 0, as pick reads them; and
# `failed <variant>` for the others.
summary() {
	local v size
	for v in $variants; do
		size=$(wc -c < "$2/$v/busybox")
		awk -v v="$v" -v size="$((size))" -v rounds="$rounds" '
			function median(a, n,   i, j, x) {
				for (i = 2; i <= n; i++) {
					x = a[i]
					for (j = i - 1; j >= 1 && a[j] > x; j--) a[j + 1] = a[j]
					a[j + 1] = x
				}
				return n % 2 ? a[(n + 1) / 2] : (a[n / 2] + a[n / 2 + 1]) / 2
			}
			$1 == "M" && $3 == v {
				if ($8 != "0") bad = 1
				cpu[$2] += $5
				wall[$2] += $6
				if ($7 > rss) rss = $7
				count++
			}
			END {
				if (bad || count != rounds * 6) { print "failed " v; exit }
				for (r = 1; r <= rounds; r++) { c[r] = cpu[r]; w[r] = wall[r] }
				printf "%s %.2f %.2f %d %d\n", v, median(c, rounds), median(w, rounds), rss, size
			}' "$1"
	done
}

case ${1:-} in
	--select)
		pick "$2"
		exit
		;;
	'' | -*)
		echo "usage: device-busybox.sh <device host> [<variants folder>]" >&2
		exit 2
		;;
esac

host=$1
out=${2:-$here/build/out}
rounds=${ROUNDS:-5}
ftp_port=${FTP_PORT:-42121}
telnet_port=${TELNET_PORT:-42323}
report_dir=${REPORT_DIR:-$here/build/device}
remote=/tmp/device-busybox
variants='Os O2 O3 Os-lto O2-lto O3-lto'

case $rounds in
	'' | *[!0-9]* | 0*)
		echo "device-busybox.sh: ROUNDS is '$rounds', not a whole number of 1 or more" >&2
		exit 2
		;;
esac
for v in $variants; do
	[ -f "$out/$v/busybox" ] || {
		echo "device-busybox.sh: no $out/$v/busybox; build-busybox.sh --all builds it" >&2
		exit 2
	}
done

local_dir=$(mktemp -d)
copied=
status=0

# The device's root has an empty password: ssh asks this for it.
printf '#!/bin/sh\necho\n' > "$local_dir/askpass"
chmod +x "$local_dir/askpass"

# on <command>: runs the command on the device, its stdin this one's.
on() {
	SSH_ASKPASS=$local_dir/askpass SSH_ASKPASS_REQUIRE=force DISPLAY=${DISPLAY:-:0} \
		ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
		-o ConnectTimeout=10 -o ServerAliveInterval=10 -o NumberOfPasswordPrompts=1 \
		-o PubkeyAuthentication=no -o HostKeyAlgorithms=+ssh-rsa "root@$host" "$1"
}

# The check that nothing is left, read by the device's sh from stdin: no
# process of the check has the folder in its command line.
cat > "$local_dir/check.sh" << 'EOF'
d=/tmp/device-busybox
[ ! -e $d ] || echo "folder: $d"
grep " $d" /proc/mounts | sed 's/^/mount: /'
cat /sys/block/loop*/loop/backing_file 2> /dev/null | grep "$d" | sed 's/^/loop: /'
for p in /proc/[0-9]*; do
	c=$(tr '\0' ' ' < $p/cmdline 2> /dev/null)
	case $c in *"$d"*) echo "process: ${p#/proc/} $c" ;; esac
done
EOF

# finish: on every exit, ends what the script left on the device, checks
# that nothing is left, and writes the report.
finish() {
	local left
	set +e
	if [ -n "$copied" ]; then
		on "sh $remote/device-busybox-run.sh cleanup" > "$local_dir/cleanup.txt" 2>&1
		left=$(on 'sh -s' < "$local_dir/check.sh" 2>&1)
		{
			echo
			echo '## Left on the device'
			echo
			if [ -z "$left" ]; then
				echo 'Nothing: no folder, mount, loop device or process of the script.'
			else
				status=1
				echo '```'
				echo "$left"
				cat "$local_dir/cleanup.txt"
				echo '```'
			fi
		} >> "$local_dir/report.md"
	fi
	if [ -f "$local_dir/report.md" ]; then
		mkdir -p "$report_dir"
		stamp=$(date +%Y%m%d-%H%M%S)
		cp "$local_dir/report.md" "$report_dir/report-$stamp.md"
		[ ! -f "$local_dir/measurements.txt" ] || cp "$local_dir/measurements.txt" "$report_dir/measurements-$stamp.txt"
		echo "device-busybox.sh: report in $report_dir/report-$stamp.md"
	fi
	rm -rf "$local_dir"
	exit "$status"
}
# A step that fails ends the run through here as well.
trap '[ $? -eq 0 ] || status=1; finish' EXIT
trap 'exit 130' INT TERM

# The kit: variants, the device half and the test data.
kit=$local_dir/kit
mkdir -p "$kit/data/roms"
for v in $variants; do
	mkdir -p "$kit/variants/$v"
	cp "$out/$v/busybox" "$kit/variants/$v/busybox"
	chmod 755 "$kit/variants/$v/busybox"
done
cp "$here/device-busybox-run.sh" "$kit/"
awk 'BEGIN {
	for (i = 1; i <= 16000; i++) {
		k = i % 8
		if (k == 0) printf "/mnt/SDCARD/Roms/GBA%d/Game %05d (USA) (Disk %d).zip\n", i % 13, i, i % 3 + 1
		else if (k == 1) printf "key_%d = \"value %d\"\n", i, i * 7
		else if (k == 2) printf "  %d root      0:00 udhcpc -i wlan0 -s /etc/init.d/udhcpc.script\n", i
		else if (k == 3) printf "Content-Length: %d\n", i * 31
		else if (k == 4) printf "%d\n", i * 17 % 1000
		else if (k == 5) printf "[core]\n"
		else if (k == 6) printf "  path = /mnt/SDCARD/Saves/CurrentProfile/config/core%d/cpuclock.txt\n", i % 40
		else printf "Name: \"Game %d\" (Europe) ./roms/x%d.cfg grep\n", i, i
	}
}' > "$kit/data/text.txt"
awk 'BEGIN { for (i = 1; i <= 20000; i++) print (i * 7919) % 100003 }' > "$kit/data/numbers.txt"
for s in 1 2 3 4 5 6 7 8 9 10 11 12; do
	mkdir -p "$kit/data/roms/System$s/Game $s (Disk 1)"
	for g in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
		: > "$kit/data/roms/System$s/Game $g (USA) (Disk 1).cue"
		: > "$kit/data/roms/System$s/Game $g (USA).zip"
	done
	: > "$kit/data/roms/System$s/Game 1 (USA).m3u"
	: > "$kit/data/roms/System$s/Game $s (Disk 1)/Track 01.bin"
done

{
	echo '# BusyBox variants on the device'
	echo
	echo "Device $host, $(date '+%Y-%m-%d %H:%M'), $rounds rounds of the battery (sed, grep, awk, find, sort, cut) per variant, each command under the variant's own \`time -v\`."
} > "$local_dir/report.md"

copied=yes
(cd "$kit" && COPYFILE_DISABLE=1 tar --format ustar -cf - .) |
	on "rm -rf $remote && mkdir -p $remote && cd $remote && tar xf -"

echo "device-busybox.sh: timing the variants, $rounds rounds" >&2
# shellcheck disable=SC2086 # the variants are words
on "sh $remote/device-busybox-run.sh bench $rounds $variants" > "$local_dir/measurements.txt"
summary "$local_dir/measurements.txt" "$out" > "$local_dir/summary.txt"
grep -v '^failed ' "$local_dir/summary.txt" > "$local_dir/numbers.txt" || true
{
	echo
	echo '| Variant | CPU time (s) | Wall-clock time (s) | Max RSS (KB) | Size (bytes) |'
	echo '|---|---|---|---|---|'
	while read -r v cpu wall rss size; do
		if [ "$v" = failed ]; then
			echo "| $cpu | failed | | | |"
		else
			echo "| $v | $cpu | $wall | $rss | $size |"
		fi
	done < "$local_dir/summary.txt"
	echo
	echo 'CPU time (user + sys) and wall-clock time: the median over the rounds of the whole battery. Max RSS: the largest of any command. A variant whose command failed or went unread is out of the selection.'
} >> "$local_dir/report.md"
if [ ! -s "$local_dir/numbers.txt" ]; then
	echo -e '\nWinner: none, no variant ran the whole battery.' >> "$local_dir/report.md"
	exit 1
fi
read -r winner rule < <(pick "$local_dir/numbers.txt")
echo -e "\nWinner: **$winner**, decided by: $rule." >> "$local_dir/report.md"

echo "device-busybox.sh: functional cases with $winner" >&2
{
	echo
	echo "## Functional cases, with $winner"
	echo
} >> "$local_dir/report.md"
on "sh $remote/device-busybox-run.sh cases $winner $ftp_port $telnet_port" >> "$local_dir/report.md" 2>&1

# reached <case> <expected> <output>: the case of a server reached from here.
reached() {
	local result=fail
	if grep -aq "$2" <<< "$3"; then result=pass; fi
	# shellcheck disable=SC2016 # Markdown's fences
	printf '### %s: %s\n```\n%s\n```\n' "$1" "$result" "$(tr -cd '[:print:]\n' <<< "$3")" >> "$local_dir/report.md"
}
ftp=$(printf 'USER anonymous\r\nPASS x\r\nSIZE hello.txt\r\nQUIT\r\n' | nc -w 10 "$host" "$ftp_port" 2>&1) || true
reached ftpd '^213 23' "nc $host $ftp_port, USER, PASS, SIZE hello.txt, QUIT:
$ftp"
telnet=$(nc -d -w 10 "$host" "$telnet_port" 2>&1) || true
reached telnetd 'device-busybox telnetd ok' "nc -d $host $telnet_port:
$telnet"
on "sh $remote/device-busybox-run.sh stop" >> "$local_dir/report.md" 2>&1

if grep -q '^### .*: fail$' "$local_dir/report.md"; then
	status=1
fi
