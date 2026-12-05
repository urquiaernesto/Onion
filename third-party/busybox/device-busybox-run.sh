#!/bin/sh
# The device half of device-busybox.sh. Runs on the Miyoo Mini Plus under the
# Stock firmware's sh, from the folder device-busybox.sh copies it to under
# /tmp, which holds variants/<variant>/busybox and data/. It writes only in
# that folder, and runs, stops and mounts only what it starts itself.
#
#   sh device-busybox-run.sh bench <rounds> <variant>...
#     ROUNDS rounds; each starts the order of the variants one further along.
#     Every battery command runs under the variant's own `time -v`, and gives
#     one line: M <round> <variant> <tool> <cpu s> <wall s> <max RSS KB>
#     <exit status>.
#   sh device-busybox-run.sh cases <variant> <ftp port> <telnet port>
#     The functional cases with that variant, each as `### <case>: pass` or
#     `fail` (or `skip`) and its output. Leaves ftpd (under tcpsvd) and
#     telnetd running on their ports, for the development machine to reach.
#   sh device-busybox-run.sh stop
#     Stops the servers and reports the case `stopped`.
#   sh device-busybox-run.sh cleanup
#     Stops a bench or cases runner still going, kills every process it
#     started, unmounts every mount under the folder,
#     frees its loop devices and removes the folder.
#
# The forms of the battery and of rm, mount, ps, pgrep, pkill and killall are
# those of Onion's scripts under static/.

dir=$(cd "$(dirname "$0")" && pwd)
case $dir in
	/tmp/?*) ;;
	*)
		echo "device-busybox-run.sh: $dir is not a folder under /tmp" >&2
		exit 2
		;;
esac
cd "$dir" || exit 2

# battery <tool>: the commands of the battery for that tool, run by the
# variant's sh under set -e, with $bb its binary and the working directory
# the folder.
# shellcheck disable=SC2016,SC2028 # printed for the variant's sh to expand
battery() {
	case $1 in
		sed) echo '$bb sed -e "s/ ([^()]*)//g" -e "s/^.*:\s*\"\(.*\)\".*$/\1/" data/text.txt
			$bb sed -n "/^[ \t]*\[core\]/,/\[/s/^[ \t]*path[ \t]*=[ \t]*//p" data/text.txt
			$bb sed "s@./@@g" data/text.txt' ;;
		grep) echo '$bb grep -o "/Roms/[^/]*" data/text.txt
			$bb grep -v grep data/text.txt | $bb grep -c "udhcpc"
			$bb grep -qE "^[0-9]+$" data/text.txt
			$bb grep -i "content-length" data/text.txt' ;;
		awk) echo '$bb awk -F"\"" "{print \$2}" data/text.txt
			$bb awk "{for(i=4;i<=NF;++i) printf \$i\" \"; print \"\"}" data/text.txt
			$bb awk "{split(\$0,a,\"=\"); print a[2]}" data/text.txt
			$bb awk -F. "{print tolower(\$NF)}" data/text.txt' ;;
		find) echo '$bb find data/roms -maxdepth 2 -type f
			$bb find data/roms ! -iname "*.m3u" -type f -iname "game*.*[cC][uU][eE]"
			$bb find data/roms -type d -name "*Disk*"' ;;
		sort) echo '$bb sort data/text.txt
			$bb sort -n -r data/numbers.txt
			$bb sort -u data/text.txt' ;;
		cut) echo '$bb cut -d"/" -f3 data/text.txt
			$bb cut -d "=" -f2 data/text.txt
			$bb cut -d":" -f2 data/text.txt' ;;
	esac
}

# timed <round> <variant> <tool>: one battery command under the variant's
# time -v, as one M line. Its wall-clock time reads h:mm:ss, m:ss.cc or
# BusyBox's `XmY.YYs`.
timed() {
	bb=$dir/variants/$2/busybox
	export bb
	"$bb" time -v "$bb" sh -c "set -e; { $(battery "$3"); } > /dev/null 2>&1" 2> time.out
	status=$?
	awk -v r="$1" -v v="$2" -v t="$3" -v st="$status" '
		function seconds(e,   n, p, i, s) {
			if (e ~ /[hms]/) {
				s = 0
				n = split(e, p, " ")
				for (i = 1; i <= n; i++) {
					if (p[i] ~ /h$/) s += 3600 * p[i]
					else if (p[i] ~ /m$/) s += 60 * p[i]
					else s += p[i]
				}
				return s
			}
			n = split(e, p, ":")
			s = 0
			for (i = 1; i <= n; i++) s = s * 60 + p[i]
			return s
		}
		/User time \(seconds\)/ { u = $NF }
		/System time \(seconds\)/ { s = $NF }
		/Elapsed \(wall clock\)/ { sub(/.*\): /, ""); w = seconds($0) }
		/Maximum resident set size/ { m = $NF }
		END {
			if (u == "" || s == "" || w == "" || m == "") st = "unread"
			printf "M %s %s %s %.2f %.2f %d %s\n", r, v, t, u + s, w, m, st
		}' time.out
}

bench() {
	rounds=$1
	shift
	round=1
	while [ "$round" -le "$rounds" ]; do
		# This round's order: the variants from the round-th on, then those
		# before it.
		skip=$(((round - 1) % $#))
		i=0
		first=
		last=
		for v; do
			if [ "$i" -lt "$skip" ]; then last="$last $v"; else first="$first $v"; fi
			i=$((i + 1))
		done
		for v in $first $last; do
			for tool in sed grep awk find sort cut; do
				timed "$round" "$v" "$tool"
			done
		done
		round=$((round + 1))
	done
	rm -f time.out
}

# report <case> <pass|fail|skip> <output>
report() {
	echo "### $1: $2"
	echo '```'
	printf '%s\n' "$3"
	echo '```'
}

# started <command...>: starts the command in the background, in a session
# of its own (it outlives the ssh session), and keeps its pid in pids.
started() {
	setsid nohup "$@" > /dev/null 2>&1 < /dev/null &
	echo $! >> pids
	echo $!
}

# ours <pid>: whether the process is alive and one this script started:
# one of pids whose command line names the folder.
ours() {
	# Not grep -x: the Stock 1.20.2's never matches a non-empty line.
	grep -q "^$1\$" pids 2> /dev/null || return 1
	tr '\0' ' ' < "/proc/$1/cmdline" 2> /dev/null | grep -q "$dir"
}

gone() {
	t=0
	while [ "$t" -lt 20 ]; do
		[ -d "/proc/$1" ] || return 0
		# A zombie is gone as a process: its parent has yet to wait.
		grep -q '^State:.*Z' "/proc/$1/status" 2> /dev/null && return 0
		sleep 0.2 2> /dev/null || sleep 1
		t=$((t + 1))
	done
	return 1
}

case_rm() {
	mkdir -p rmcase/d/a/b rmcase/e
	echo x > rmcase/f1
	echo x > rmcase/f2
	echo x > rmcase/d/a/b/c.txt
	echo x > rmcase/e/lock
	out=$(
		$bb rm -f rmcase/f1 && echo 'rm -f file: ok'
		$bb rm -f rmcase/missing 2> /dev/null && echo 'rm -f missing: ok'
		$bb rm -rf rmcase/d/ && echo 'rm -rf dir/: ok'
		$bb rm -f \
			rmcase/f2 \
			rmcase/e/lock && echo 'rm -f several: ok'
		$bb rm -rf rmcase/e rmcase/nothing && echo 'rm -rf several: ok'
		ls -A rmcase
	)
	left=$(ls -A rmcase)
	if [ "$(echo "$out" | grep -c ': ok$')" = 5 ] && [ -z "$left" ]; then
		report rm pass "$out"
	else
		report rm fail "$out"
	fi
	rmdir rmcase
}

case_mount_bind() {
	mkdir -p bind/src bind/target
	echo bound > bind/src/file
	out=$(
		$bb mount -o bind "$dir/bind/src" "$dir/bind/target" 2>&1 && echo 'mount -o bind: ok'
		$bb mount | grep -q "$dir/bind/target" && echo 'listed by mount: ok'
		[ "$(cat bind/target/file 2>&1)" = bound ] && echo 'content: ok'
		$bb umount "$dir/bind/target" 2>&1 && echo 'umount: ok'
		grep -q "$dir/bind/target" /proc/mounts || echo 'gone from /proc/mounts: ok'
	)
	if [ "$(echo "$out" | grep -c ': ok$')" = 5 ]; then
		report mount-bind pass "$out"
	else
		report mount-bind fail "$out"
	fi
}

case_mount_loop() {
	mkdir -p loop/target
	$bb dd if=/dev/zero of=loop/image bs=1024 count=1024 2> /dev/null
	out=$($bb mkdosfs loop/image 2>&1) || {
		report mount-loop fail "mkdosfs: $out"
		return
	}
	# Decided before mounting: without the driver the variant's mount -o loop
	# would still create /dev/loop0 (CONFIG_FEATURE_MOUNT_LOOP_CREATE).
	if ! grep -q ' loop$' /proc/devices; then
		report mount-loop skip "the kernel has no loop driver: no loop in /proc/devices"
		return
	fi
	if ! out=$($bb mount -o loop "$dir/loop/image" "$dir/loop/target" 2>&1); then
		report mount-loop fail "mount -o loop: $out"
		return
	fi
	out=$(
		echo 'mount -o loop: ok'
		echo written > loop/target/file && [ "$(cat loop/target/file)" = written ] && echo 'write and read: ok'
		$bb umount -d "$dir/loop/target" 2>&1 && echo 'umount -d: ok'
		grep -q "$dir/loop/target" /proc/mounts || echo 'gone from /proc/mounts: ok'
		cat /sys/block/loop*/loop/backing_file 2> /dev/null | grep -q "$dir" || echo 'loop device freed: ok'
	)
	if [ "$(echo "$out" | grep -c ': ok$')" = 5 ]; then
		report mount-loop pass "$out"
	else
		report mount-loop fail "$out"
	fi
}

# sleeper <name>: a script of that name that does nothing for ten minutes,
# whose process name (comm) is the name.
sleeper() {
	# shellcheck disable=SC2016 # the sleeper's own
	printf '#!/bin/sh\nn=0\nwhile [ $n -lt 600 ]; do sleep 1; n=$((n + 1)); done\n' > "$1"
	chmod +x "$1"
}

# columns <ps output> <pid>: the header, and the fields of the pid's line
# that Onion's scripts read: the PID, USER, and COMMAND from field 4 on.
columns() {
	echo "$1" | awk -v pid="$2" '
		NR == 1 { $1 = $1; print "header: " $0 }
		$1 == pid { printf "pid: %s user: %s command:", $1, $2; for (i = 4; i <= NF; ++i) printf " %s", $i; print "" }'
}

case_ps_top() {
	sleeper bbtsleep
	pid=$(started "$dir/bbtsleep")
	sleep 1
	out=
	ok=1
	for form in '' '-e'; do
		# shellcheck disable=SC2086 # the empty form is no argument
		stock=$(columns "$(/bin/busybox ps $form)" "$pid")
		# shellcheck disable=SC2086
		ours=$(columns "$($bb ps $form)" "$pid")
		out="$out
ps $form, 1.20.2: $stock
ps $form, variant: $ours"
		[ "$stock" = "$ours" ] && echo "$ours" | grep -q "^pid: $pid " || ok=0
	done
	if [ "$ok" = 1 ]; then report ps pass "$out"; else report ps fail "$out"; fi
	# top: the PID first and the command on the process's line.
	out=
	ok=1
	for b in /bin/busybox "$bb"; do
		line=$($b top -b -n 1 | awk -v pid="$pid" '$1 == "PID" { print "header: " $0 } $1 == pid { print "line: " $0 }')
		out="$out
$b top -b -n 1:
$line"
		echo "$line" | grep -q "^line: *$pid .*bbtsleep" || ok=0
	done
	if [ "$ok" = 1 ]; then report top pass "$out"; else report top fail "$out"; fi
	kill "$pid" 2> /dev/null
	gone "$pid"
}

case_process_applets() {
	sleeper bbtsleepa
	sleeper bbtsleepb
	sleeper bbtsleepc
	a=$(started "$dir/bbtsleepa")
	b=$(started "$dir/bbtsleepb")
	c=$(started "$dir/bbtsleepc")
	sleep 1
	found=$($bb pgrep bbtsleepa)
	if [ "$found" = "$a" ] && $bb pgrep bbtsleepa > /dev/null && ! $bb pgrep bbtsleepz > /dev/null; then
		report pgrep pass "pgrep bbtsleepa: $found (started $a); pgrep bbtsleepz: none"
	else
		report pgrep fail "pgrep bbtsleepa: '$found' (started $a)"
	fi
	out=$($bb pkill -9 bbtsleepb 2>&1)
	if gone "$b" && [ -d "/proc/$a" ] && [ -d "/proc/$c" ]; then
		report pkill pass "pkill -9 bbtsleepb: $b gone, $c still running $out"
	else
		report pkill fail "pkill -9 bbtsleepb: $out"
	fi
	out=$($bb killall -9 bbtsleepc 2>&1)
	if gone "$c"; then
		report killall pass "killall -9 bbtsleepc: $c gone $out"
	else
		report killall fail "killall -9 bbtsleepc: $out"
	fi
	kill "$a" 2> /dev/null
	gone "$a"
}

# listening <port>: waits up to 5 s for a listener on the port.
listening() {
	t=0
	while [ "$t" -lt 10 ]; do
		netstat -ltn 2> /dev/null | grep -q ":$1 " && return 0
		sleep 1
		t=$((t + 2))
	done
	return 1
}

start_servers() {
	mkdir -p ftp
	echo 'device-busybox ftpd ok' > ftp/hello.txt
	printf '#!/bin/sh\necho device-busybox telnetd ok\n' > banner
	chmod +x banner
	started "$bb" tcpsvd -vE 0.0.0.0 "$1" "$bb" ftpd -A "$dir/ftp" > /dev/null
	started "$bb" telnetd -F -p "$2" -l "$dir/banner" > /dev/null
	listening "$1" || echo "ftpd: nothing listens on $1" >&2
	listening "$2" || echo "telnetd: nothing listens on $2" >&2
}

# kill_ours: kills, with SIGTERM then SIGKILL, every process in pids that is
# still ours.
kill_ours() {
	[ -f pids ] || return 0
	while read -r p; do
		ours "$p" && kill "$p" 2> /dev/null
	done < pids
	while read -r p; do
		gone "$p" || { ours "$p" && kill -9 "$p" 2> /dev/null; }
	done < pids
	left=
	while read -r p; do
		gone "$p" || left="$left $p"
	done < pids
	[ -z "$left" ] || {
		echo "left running:$left"
		return 1
	}
}

# stop_runner: kills a bench or cases runner still going (an ssh server
# leaves a command without a pty running when the client goes away), with
# every process under it, so that nothing writes or mounts in the folder
# while cleanup removes it.
stop_runner() {
	r=$(cat runner 2> /dev/null) || return 0
	[ "$r" != $$ ] || return 0
	tr '\0' ' ' < "/proc/$r/cmdline" 2> /dev/null | grep -q "$dir/device-busybox-run.sh" || return 0
	# The runner's descendants, read before it dies and they lose their parent.
	under=$(cat /proc/[0-9]*/stat 2> /dev/null | awk -v r="$r" '
		{ p = $1; sub(/.*\) /, ""); parent[p] = $2 }
		END {
			mine[r] = 1
			do {
				more = 0
				for (p in parent) if (!(p in mine) && (parent[p] in mine)) { mine[p] = 1; more = 1 }
			} while (more)
			for (p in mine) if (p != r) print p
		}')
	for p in $r $under; do kill "$p" 2> /dev/null; done
	for p in $r $under; do gone "$p" || kill -9 "$p" 2> /dev/null; done
	for p in $r $under; do gone "$p"; done
}

case $1 in
	bench)
		echo $$ > runner
		shift
		bench "$@"
		;;
	cases)
		echo $$ > runner
		bb=$dir/variants/$2/busybox
		case_rm
		case_mount_bind
		case_mount_loop
		case_ps_top
		case_process_applets
		start_servers "$3" "$4"
		;;
	stop)
		if out=$(kill_ours 2>&1); then
			report stopped pass "every process the script started is gone"
		else
			report stopped fail "$out"
		fi
		;;
	cleanup)
		stop_runner
		kill_ours
		# The deepest mount first.
		awk -v d="$dir" 'index($2, d) == 1 { print $2 }' /proc/mounts | sort -r |
			while read -r m; do
				umount "$m" 2> /dev/null || umount -l "$m"
			done
		for f in /sys/block/loop*/loop/backing_file; do
			grep -q "^$dir" "$f" 2> /dev/null || continue
			loop=${f#/sys/block/}
			losetup -d "/dev/${loop%%/*}"
		done
		cd / && rm -rf "$dir"
		;;
	*)
		echo "usage: device-busybox-run.sh bench|cases|stop|cleanup ..." >&2
		exit 2
		;;
esac
