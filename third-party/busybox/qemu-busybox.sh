#!/bin/bash
# The compatibility battery: every BusyBox built here against the Stock
# firmware's 1.20.2, under qemu-arm, case by case.
#
#   qemu-busybox.sh <variant>...
#
# Run by `build-busybox.sh --battery [--all]`, or by the build itself once
# its variants pass, in the recipe's image: it needs qemu-arm-static and the
# device's glibc 2.28 in /usr/arm-linux-gnueabihf. Reads
# /busybox/build/out/<variant>/busybox, the Stock firmware's /bin/busybox as
# /busybox/build/stock/busybox-1.20.2 (copied off the device, never
# committed: md5 below), and the scripts under /static.
#
# Each case is a command line written from the forms Onion's scripts use
# (the 2026-12-01 battery, t4.sh, plus rm, mount, ps, top, pgrep, pkill and
# killall), run once with 1.20.2 and once with each variant, in a fresh
# fixture at the same path. A variant's output and status must be 1.20.2's,
# or the case must be listed in `expected` below with its reason. Then every
# script under /static must pass `sh -n` with each variant's shell.
#
# Writes /busybox/build/qemu/report.md and, per variant, <variant>-diff.txt
# (every case that differs, both outputs). Exits non-zero when a case
# differs without being listed, or a script fails `sh -n`.

set -uo pipefail

sysroot=/usr/arm-linux-gnueabihf
stock=/busybox/build/stock/busybox-1.20.2
stock_md5=3038fe4a6ea146f660b42f5813a5b6f6
out=/busybox/build/qemu
bin=/tmp/qemu-busybox/bin

[ $# -gt 0 ] || {
	echo 'usage: qemu-busybox.sh <variant>...' >&2
	exit 2
}
[ -f "$stock" ] || {
	echo "qemu-busybox.sh: no $stock: copy the device's /bin/busybox there (md5 $stock_md5)" >&2
	exit 2
}
[ "$(md5sum < "$stock" | cut -d' ' -f1)" = "$stock_md5" ] || {
	echo "qemu-busybox.sh: $stock is not the device's 1.20.2 (md5 $stock_md5)" >&2
	exit 2
}

# The differences that are expected, by case, with the reason, and what
# 1.38.0 must give there instead: its output and status. A case that differs
# and is not here, or is here but gives other than that, fails the run.
declare -A expected=(
	[sed-E-strip]='1.20.2 has no sed -E (only -r) and prints its usage; 1.38.0 accepts -E. A fix: cue_gen.sh calls sed -E, which fails on the device today'
	[sed-E-disc]='1.20.2 has no sed -E (only -r); 1.38.0 accepts it. A fix, as sed-E-strip'
	[timeout]='1.20.2 wants timeout -t SECS PROG, 1.38.0 timeout SECS PROG. No script under static/ calls timeout'
	[xargs-I]='1.20.2 has no xargs -I. No script under static/ uses it'
)
declare -A expected_out=(
	[sed-E-strip]=$'Zelda, The\nmario kart\nFinal Fantasy VII\n  Sonic  : The Hedgehog / 2\n'
	[sed-E-disc]=$'2\n'
	[timeout]=$'rc=0\n'
	[xargs-I]=$'[a b]\n'
)
declare -A expected_rc=([sed-E-strip]=0 [sed-E-disc]=0 [timeout]=0 [xargs-I]=0)

# Each binary runs through the device's dynamic loader: qemu-arm cannot
# load 1.20.2's executable by itself (it exits 1 and prints nothing).
mkdir -p "$bin" "$out"
wrapper() {
	printf '#!/bin/sh\nexec /usr/bin/qemu-arm-static -L %s %s/lib/ld-linux-armhf.so.3 %s "$@"\n' \
		"$sysroot" "$sysroot" "$2" > "$bin/$1"
	chmod +x "$bin/$1"
}
wrapper stock "$stock"
for v; do
	[ -f "/busybox/build/out/$v/busybox" ] || {
		echo "qemu-busybox.sh: no build/out/$v/busybox: build it first" >&2
		exit 2
	}
	wrapper "$v" "/busybox/build/out/$v/busybox"
done

# --- The helpers the cases call: exported, so that `bash -c` sees them. The
# cases that start processes are functions, so that the case's own command
# line, which pgrep -f and pkill -f read, holds none of the names.

# fixture <dir>: the files the cases work on.
fixture() {
	rm -rf "$1"
	mkdir -p "$1/roms/sub" "$1/roms/Game (USA) (Disc 2)" "$1/zip"
	cd "$1" || exit 1
	printf 'Zelda, The (USA).gba\nmario kart (Europe) (Rev 1).sfc\nFinal Fantasy VII (Disc 2).bin\n  Sonic  : The Hedgehog / 2  \n' > names.txt
	printf 'Core="gpsp"\nRomFile="a b.gba"\nRomDir="/mnt/SDCARD/Roms/GBA"\ndefault_core=gpsp\n' > game.cfg
	printf '{\n\t"label":\t"Onion OTA update",\n\t"type": 5,\n\t"launch":\t"launch.sh"\n}\n' > config.json
	printf '10 beta\n9 alpha\n100 gamma\nAlpha x\nbeta y\n' > sort.txt
	printf 'a:b:c\n1:2:3\nx : y : z\n' > cut.txt
	for f in a.gba b.GBA c.m3u "d e.gba" sub/f.bin; do printf 'data-%s' "$f" > "roms/$f"; done
	printf 'hello\n' > zip/one.txt
	printf 'world!!\n' > zip/two.txt
	(cd zip && python3 -c "import zipfile;z=zipfile.ZipFile('../t.zip','w');z.write('one.txt');z.write('two.txt');z.close()")
	touch -d '2024-01-02 03:04:05' roms/a.gba names.txt
	ln -s names.txt l1
}

# start <name>: starts a native sleep under that name, in the background,
# and prints its pid, which run kills after the case. Through python, which
# gives SIGINT and SIGQUIT their default action back: bash starts a
# background process with both ignored.
start() {
	local p=/tmp/qemu-busybox/p/$1
	[ -e "$p" ] || cp /bin/sleep "$p"
	python3 -c 'import os, signal, sys
signal.signal(signal.SIGINT, signal.SIG_DFL)
signal.signal(signal.SIGQUIT, signal.SIG_DFL)
os.execv(sys.argv[1], sys.argv[1:])' "$p" 600 > /dev/null 2>&1 &
	echo $! | tee -a /tmp/qemu-busybox/pids
}

# state <pid>: running, or gone (exited, or a zombie not yet reaped).
state() {
	local s
	sleep 0.3
	s=$(awk '{ print $3 }' "/proc/$1/stat" 2> /dev/null)
	if [ -z "$s" ] || [ "$s" = Z ]; then echo gone; else echo running; fi
}

# The pids are this run's: the cases print what they found, never a pid.
case_pgrep() {
	local a
	a=$(start bbtsleepa)
	sleep 0.3
	[ "$($b pgrep bbtsleepa)" = "$a" ] && echo 'pgrep name: its pid'
	$b pgrep bbtsleepz; echo "pgrep none: rc=$?"
	[ "$($b pgrep -f 'bbtsleepa 600')" = "$a" ] && echo 'pgrep -f: its pid'
	if $b pgrep bbtsleepa > /dev/null; then echo 'if pgrep: yes'; fi
	kill "$a"
}

case_pkill() {
	local a b2 c d e
	a=$(start bbtsleepb)
	b2=$(start bbtsleepx)
	c=$(start bbtsleepc)
	d=$(start bbtsleepd)
	e=$(start bbtsleepe)
	sleep 0.3
	$b pkill -9 bbtsleepb; echo "pkill -9: rc=$? $(state "$a"), other name $(state "$b2")"
	$b pkill -2 -f 'bbtsleepc 600'; echo "pkill -2 -f: rc=$? $(state "$c")"
	$b pkill -3 bbtsleepd; echo "pkill -3: rc=$? $(state "$d")"
	$b pkill bbtsleepe; echo "pkill: rc=$? $(state "$e")"
	$b pkill -9 -f 'bbtsleepx 600'; echo "pkill -9 -f: rc=$? $(state "$b2")"
	$b pkill -9 bbtsleepz; echo "pkill none: rc=$?"
	wait 2> /dev/null
}

case_killall() {
	local a c d e
	a=$(start bbtsleepk)
	c=$(start bbtsleepl)
	d=$(start bbtsleepm)
	e=$(start bbtsleepn)
	sleep 0.3
	$b killall -9 bbtsleepk; echo "killall -9: rc=$? $(state "$a")"
	$b killall -2 bbtsleepl; echo "killall -2: rc=$? $(state "$c")"
	$b killall -SIGUSR1 bbtsleepm; echo "killall -SIGUSR1: rc=$? $(state "$d")"
	$b killall bbtsleepn; echo "killall: rc=$? $(state "$e")"
	$b killall -q bbtsleepz; echo "killall -q none: rc=$?"
	$b killall -9 bbtsleepz; echo "killall none: rc=$?"
	wait 2> /dev/null
}

# The forms of static/: `ps | grep X | grep -v grep` (is it running),
# `ps | grep bftpd | grep -v grep | awk '{for(i=4;i<=NF;++i) printf $i" "}'`
# (its command, from field 4), `ps -e | grep "[w]pa_supplicant" | awk
# 'NR==1{print $1}'` (its pid). The header, with its spacing evened out.
case_ps() {
	local f
	f=$(start bbtsleepf)
	sleep 0.3
	$b ps | $b head -1 | $b awk '{ $1 = $1; print }'
	$b ps -e | $b head -1 | $b awk '{ $1 = $1; print }'
	[ "$($b ps | $b grep bbtsleepf | $b grep -v grep)" != "" ] && echo 'ps | grep: running'
	[ "$($b ps | $b grep bbtsleepz | $b grep -v grep)" = "" ] && echo 'ps | grep none: empty'
	$b ps | $b grep bbtsleepf | $b grep -v grep | $b awk '{for(i=4;i<=NF;++i) printf $i" "}'
	echo
	[ "$($b ps -e | $b grep "[b]btsleepf" | $b awk 'NR==1{print $1}')" = "$f" ] && echo 'ps -e pid: its pid'
	$b ps | $b awk -v p="$f" '$1 == p { print "user: " $2 }'
	kill "$f"
}

# top: no script under static/ calls it. The pid first and the command last
# on the process's line; the header's columns differ (below).
case_top() {
	local t
	t=$(start bbtsleept)
	sleep 0.3
	$b top -b -n 1 | $b awk -v p="$t" '$1 == p { print "pid first, command: " $NF " " $(NF - 1) }'
	$b top -b -n 1 | $b awk '$1 == "PID" { print "columns: " NF }'
	kill "$t"
}

# rm, in the forms of the device script's case.
case_rm() {
	mkdir -p rmcase/d/a/b rmcase/e rmcase/g
	echo x > rmcase/f1
	echo x > rmcase/f2
	echo x > rmcase/d/a/b/c.txt
	echo x > rmcase/e/lock
	echo x > rmcase/g/1.tmp
	echo x > rmcase/g/2.tmp
	$b rm -f rmcase/f1; echo "rm -f file: rc=$?"
	$b rm -f rmcase/missing; echo "rm -f missing: rc=$?"
	$b rm rmcase/missing; echo "rm missing: rc=$?"
	$b rm -rf rmcase/d/; echo "rm -rf dir/: rc=$?"
	$b rm -f rmcase/f2 rmcase/e/lock; echo "rm -f several: rc=$?"
	$b rm -rf rmcase/g/*.tmp; echo "rm -rf glob: rc=$?"
	$b rm -r rmcase/e rmcase/g; echo "rm -r dirs: rc=$?"
	$b rm rmcase 2> /dev/null; echo "rm dir without -r: rc=$?"
	ls -A rmcase
}

# mount, as far as a container allows: the listing. Mounting and unmounting
# need the device: device-busybox.sh's run of 2026-12-04 passed mount -o
# bind and umount with O2 (the kernel has no loop driver).
case_mount() {
	$b mount | $b grep -q ' on / ' && echo 'mount lists /: yes'
	$b mount | $b grep -c ' on /proc '
}

export -f fixture start state case_pgrep case_pkill case_killall case_ps case_top case_rm case_mount

# --- The cases: name, then command line. $b is the BusyBox under test, as
# an external command too (for -exec, timeout and env).
names=()
cases=()
c() {
	names+=("$1")
	cases+=("$2")
}

c sed-E-strip "\$b sed -E 's/\\(.*\\)//g' names.txt | \$b sed 's/\\..*\$//' | \$b sed 's/[[:space:]]*\$//'"
c sed-E-disc "\$b sed -E 's/.*(Track|Disc|Disk) ([0-9]+).*/\\2/;t;d' names.txt"
c sed-r "\$b sed -r 's/\\(.*\\)//g' names.txt | \$b sed 's/\\..*\$//' | \$b sed 's/[[:space:]]*\$//'"
c sed-n-p "\$b sed -n 's/\\(.*\\) (.*)/\\1/p' names.txt"
c sed-ne-alt "\$b sed -ne 's/.*, \\(A\\|The\\|An\\).*/\\1/p' names.txt"
c sed-tr "\$b sed -e 's/\\s*:\\s*/ - /g' names.txt | \$b sed -e 's/\\//, /g' | \$b tr -cd \"A-Z a-z0-9().,_'-\""
c sed-d "\$b sed '1,3d;\$d' names.txt"
c sed-i "cp names.txt n2.txt; \$b sed -i 's/USA/EUR/' n2.txt; cat n2.txt"
c sed-i-append "cp game.cfg g2.cfg; \$b sed -i '/^RomFile=/d' g2.cfg; \$b sed -i '\$ a added=1' g2.cfg; cat g2.cfg"
c sed-json "\$b sed -e 's/^.*:\\s*//g' config.json | \$b sed -e 's/\\s*,\$//g' | \$b xargs | \$b awk '{ print \$2 }'"
c grep-cut "\$b grep 'RomFile=' game.cfg | \$b cut -d '=' -f2 | \$b grep -o '\".*\"' | \$b tr -d '\"'"
c grep-q "\$b grep -q gpsp game.cfg; echo rc=\$?; \$b grep -qF 'a b.gba' game.cfg; echo rc=\$?; \$b grep -Fxq 'default_core=gpsp' game.cfg; echo rc=\$?"
c grep-E "\$b grep -Eo '([0-9]+) files' <<< 'x 2 files y'; \$b grep -qE '^(Core|RomDir)=' game.cfg; echo rc=\$?"
c grep-v-i-c-n "\$b grep -v Core game.cfg | \$b grep -i ROMDIR; \$b grep -c = game.cfg; \$b grep -n default game.cfg"
c awk-F "\$b awk -F. '{print \$NF}' names.txt; \$b awk -F'=' '/default_core/{print \$2}' game.cfg"
c awk-v-printf "echo '10 20 30 40' | \$b awk -v step=3 '{printf \"%.0f\", \$1 + (\$4 - \$1) * step / 10}'"
c awk-skip "\$b awk -v search=type '\$0 ~ search{n=2}; n {n--; next}; 1' config.json"
c awk-split "\$b awk '{split(\$0,a,\"=\"); print a[2]}' game.cfg | \$b xargs"
c awk-fields "echo 'a b c d e f' | \$b awk '{for(i=4;i<=NF;++i) printf \$i\" \"}'"
c awk-nr-end "\$b awk 'NR==2{print \$2}' sort.txt; \$b awk '{ s += \$1 } END { print s, NR, length(\$0), toupper(\$2), substr(\$2,2,2), index(\$2,\"e\") }' sort.txt"
c awk-builtins "\$b awk 'BEGIN{printf \"%d %5.2f %s %x\\n\", 42.9, 3.14159, \"s\", 255; print length(\"héllo\"); print tolower(\"ABC\") ; print 7%3, 2^10, int(-3.7)}'"
c awk-gsub-match "\$b awk 'BEGIN{n=split(\"a,b,,c\",p,\",\"); print n; s=\"foo bar foo\"; gsub(/foo/,\"X\",s); print s; print match(\"abcdef\",/cd/), RSTART, RLENGTH}'"
c cut "\$b cut -d: -f1 cut.txt | \$b xargs; \$b cut -d: -f2- cut.txt; \$b cut -c 5- names.txt; \$b cut -d ' ' -f1 sort.txt"
c tr "\$b tr -d '\"' < config.json | \$b tr -d '\\t'; echo AbC | \$b tr 'a-z' 'A-Z'; echo 'a  b' | \$b tr -s ' '"
c sort "\$b sort sort.txt; echo --; \$b sort -n -r sort.txt; echo --; \$b sort -f sort.txt; echo --; \$b sort -t' ' -k2 sort.txt; echo --; \$b sort -u sort.txt | \$b wc -l"
c sort-o "cp sort.txt s2.txt; \$b sort -f -o s2.txt s2.txt; cat s2.txt"
c find-iname "\$b find roms -maxdepth 1 -type f -iname '*.gba' | \$b sort"
c find-not "\$b find roms ! -iname '*.m3u' -type f -iname 'd*.*' | \$b sed -e 's/^//' | \$b sort"
c find-type "\$b find roms -name '*.bin' -type f 2>/dev/null | \$b sort; \$b find roms -type d | \$b sort; \$b find roms -maxdepth 1 -type f -iname 'A.GBA' | \$b grep ."
c find-exec "cd roms; \$b find . -name '*.gba' -type f -exec \$b dirname {} \\; | \$b sort -t/ -k2 | \$b uniq -c; cd .."
c stat "\$b stat -c%s roms/a.gba; \$b stat -c %s t.zip; \$b stat -c '%n %F' roms; \$b stat -c %Y roms/a.gba"
c basename-dirname "\$b basename '/a/b/c d.gba'; \$b basename '/a/b/c d.gba' .gba; \$b dirname '/a/b/c d.gba'; \$b dirname file; \$b dirname /"
c unzip-count "\$b unzip -l t.zip | \$b tail -1 | \$b grep -Eo '([0-9]+) files' | \$b sed 's/[^0-9]*//g'"
c unzip-list "\$b unzip -l t.zip | \$b sed '1,3d;\$d' | \$b sed '\$d' | \$b sort -n -r | \$b awk '{print \$1, \$NF}'"
c unzip-extract "mkdir u; \$b unzip -o t.zip -d u >/dev/null; echo rc=\$?; ls u; cat u/two.txt"
c sums "\$b md5sum names.txt | \$b awk '{ print \$1; }'; \$b sha256sum names.txt | \$b cut -d' ' -f1; \$b sha1sum < names.txt"
c sha256sum-c "echo x > chk.txt; \$b sha256sum chk.txt > chk.sum; \$b sha256sum -c chk.sum; echo rc=\$?; echo y > chk.txt; \$b sha256sum -c chk.sum 2>&1; echo rc=\$?"
c seq-expr "\$b seq 0 5 | \$b xargs; \$b seq 1 3; \$b expr 4 + 1; \$b expr length abc; \$b expr 10 / 3"
c printf-dd "\$b printf '%s|%5d|%-5s|%03d|%x\\n' a 42 b 7 255; \$b printf '%b' 'a\\tb\\n'; \$b printf '%s' 'MiXed' | \$b dd conv=lcase 2>/dev/null; echo"
c echo "\$b echo -e 'a\\tb\\033[1;34mX'; \$b echo -n no-newline; \$b echo; \$b echo -ne 'x\\n'"
c head-tail-wc "\$b head -n 2 names.txt; \$b head -1 names.txt; \$b tail -1 names.txt; \$b tail -n 2 names.txt; \$b wc -l < names.txt; \$b wc -c names.txt"
c date "TZ=UTC \$b date -u -d '2024-01-02 03:04:05' '+%Y-%m-%d %H:%M:%S %s'; TZ=UTC \$b date -u -d @1700000000 '+%F %T'; TZ=UTC \$b date -d '2024-01-02 03:04:05' +%s"
c readlink-realpath "\$b readlink l1; \$b realpath l1; \$b realpath roms/../names.txt"
c cp-mv "mkdir -p m/a; echo 1 > m/a/x; echo 2 > m/y; \$b cp -f m/y m/z; \$b cp -r m m2; \$b mv -f m/z m/w; \$b mv -n -- m/w m/y; echo rc=\$?; \$b ls -1 m m2 | \$b sort"
c ls "mkdir -p e/d; \$b ls -a e | \$b xargs; \$b ls -A e | \$b wc -l; \$b ls -1 roms | \$b sort; \$b ls -1 roms | \$b wc -l"
c touch-test-mkdir "\$b touch t1; \$b test -f t1 && echo yes; \$b [ -L l1 ] && echo link; \$b mkdir -p p/q/r; \$b test -d p/q/r && echo deep"
c mktemp "f=\$(\$b mktemp); [ -f \"\$f\" ] && echo made; d=\$(\$b mktemp -d); [ -d \"\$d\" ] && echo dir; rm -rf \"\$f\" \"\$d\""
c utf8 "echo 'héllo wörld' | \$b tr -cd 'a-z '; echo; echo 'Pokémon' | \$b sed 's/é/e/'; echo 'ÀB' | \$b awk '{print length(\$0)}'; echo 'ñ' | \$b wc -c"
c sh-expansions "\$b sh -c 'a=5; b=\$((a*2+1)); echo \$b; s=\"hello world\"; echo \${s%% *} \${s#* } \${#s} \${s/world/X}; [ \"\$a\" == 5 ] && echo eq; [[ \$s == hello* ]] && echo glob'"
c sh-control "\$b sh -c 'for i in 1 2 3; do case \$i in 2) continue;; esac; echo \$i; done; f() { local x=\$1; echo \"f:\$x\"; return 3; }; f a; echo rc=\$?; echo \$(( 0x10 + 010 ))'"
c sh-read-set "\$b sh -c 'IFS=: read -r a b <<EOF
k:v:w
EOF
echo \"\$a|\$b\"; set -- x y z; shift; echo \$# \$1; echo \"\${1:-def}\" \"\${nope:-def}\"; x=abc; echo \${x:1:1}'"
c sh-trap-test "\$b sh -c 'trap \"echo bye\" EXIT; echo -e \"a\\\\tb\"; printf \"%s\\n\" \"\$((7/2))\"; [ -z \"\" ] && echo empty; test 3 -gt 2 && echo gt; echo \$(echo nested \$(echo deep))'"
c sh-words "\$b sh -c 'x=\"a b  c\"; for w in \$x; do echo \"[\$w]\"; done; echo \"\$x\" | while read -r p q; do echo \"\$p/\$q\"; done; n=0; while [ \$n -lt 3 ]; do n=\$((n+1)); done; echo \$n'"
c tar-gzip-base64 "\$b tar -cf t.tar -C zip one.txt two.txt; \$b tar -tf t.tar; \$b gzip -c names.txt | \$b gunzip -c | \$b md5sum; echo aGVsbG8= | \$b base64 -d; echo; echo hello | \$b base64"
# xargs's stderr goes: head closes the pipe early and 1.38.0's xargs says
# its child died of SIGPIPE, 1.20.2's says nothing.
c xargs-head "\$b xargs -n 2 < cut.txt 2>/dev/null | \$b head -3"
c uniq-tac-rev "\$b uniq -c <<< \$'a\\na\\nb'; \$b tac names.txt | \$b head -1; \$b rev <<< abc"
c xargs-I "echo 'a b' | \$b xargs -I{} echo '[{}]'"
c diff-cmp-du "\$b diff names.txt names.txt; echo rc=\$?; \$b cmp names.txt sort.txt >/dev/null 2>&1; echo rc=\$?; \$b du -s roms | \$b awk '{print (\$1>0)}'"
c df "\$b df -m . | \$b awk 'NR==1{print \$1,\$2}'"
c timeout "\$b timeout 2 \$b sleep 0.2; echo rc=\$?"
c sleep-nice "\$b sleep 0.1; echo rc=\$?; \$b usleep 1000; echo rc=\$?; \$b nice -n 5 true; echo rc=\$?"
c hexdump-od-dd "\$b hexdump -C <<< AB | \$b head -1; \$b od -An -tx1 <<< AB; \$b dd if=names.txt bs=1 count=5 2>/dev/null; echo; \$b strings names.txt | \$b head -1"
c env-true-false "\$b env -i A=1 \$b printenv A; \$b true; echo rc=\$?; \$b false; echo rc=\$?; \$b test -e nope; echo rc=\$?; \$b basename \"\$(\$b pwd)\""
c rm case_rm
c mount case_mount
c ps case_ps
c top case_top
c pgrep case_pgrep
c pkill case_pkill
c killall case_killall

# run <binary>: every case with that binary, the output of case i in
# $result_dir/<binary>/i.out and its status in i.rc.
work=/tmp/qemu-busybox/w
run() {
	local i dir=/tmp/qemu-busybox/r/$1 rc
	mkdir -p "$dir" /tmp/qemu-busybox/p
	for i in "${!cases[@]}"; do
		(fixture "$work") > /dev/null 2>&1
		rc=0
		(cd "$work" && b=$bin/$1 timeout 120 bash -c "${cases[$i]}") > "$dir/$i.out" 2>&1 || rc=$?
		echo "$rc" > "$dir/$i.rc"
		# What the case started dies with it.
		if [ -f /tmp/qemu-busybox/pids ]; then
			xargs kill -9 < /tmp/qemu-busybox/pids 2> /dev/null
			rm /tmp/qemu-busybox/pids
			sleep 0.3
		fi
	done
}

run stock
failed=0
summary=''
for v; do
	run "$v"
	diffs=$out/$v-diff.txt
	: > "$diffs"
	same=0 listed=0 unlisted=''
	for i in "${!cases[@]}"; do
		s=/tmp/qemu-busybox/r/stock/$i
		n=/tmp/qemu-busybox/r/$v/$i
		if cmp -s "$s.out" "$n.out" && cmp -s "$s.rc" "$n.rc"; then
			same=$((same + 1))
			continue
		fi
		name=${names[$i]}
		{
			echo "=== ${name}: ${cases[$i]}"
			echo "reason: ${expected[$name]:-NOT EXPECTED}"
			echo "--- 1.20.2 (rc=$(cat "$s.rc"))"
			cat "$s.out"
			echo "--- $v (rc=$(cat "$n.rc"))"
			cat "$n.out"
		} >> "$diffs"
		if [ -n "${expected[$name]:-}" ] &&
			printf '%s' "${expected_out[$name]}" | cmp -s - "$n.out" &&
			[ "$(cat "$n.rc")" = "${expected_rc[$name]}" ]; then
			listed=$((listed + 1))
		elif [ -n "${expected[$name]:-}" ]; then
			echo "NOT AS EXPECTED: $v should give rc=${expected_rc[$name]} and:" >> "$diffs"
			printf '%s' "${expected_out[$name]}" >> "$diffs"
			unlisted="$unlisted $name"
		else
			unlisted="$unlisted $name"
		fi
	done
	[ -z "$unlisted" ] || failed=1
	line="| $v | ${#cases[@]} | $same | $listed | ${unlisted:- none} |"
	summary="$summary$line
"
	echo "$v: cases ${#cases[@]}, same $same, expected differences $listed, unexpected:${unlisted:- none}"
done

# sh -n with each variant's shell, on every script under /static: the .sh
# files, and the others whose first line names sh, ash or bash.
scripts=$(find /static -type f \( -name '*.sh' -o -exec sh -c 'head -n1 "$1" | grep -qE "^#!.*[/ ](ba|a)?sh( |$)"' _ {} \; \) -print | sort)
count=$(echo "$scripts" | wc -l)
syntax=''
for v; do
	bad=''
	while IFS= read -r f; do
		err=$("$bin/$v" sh -n "$f" 2>&1) || bad="$bad
- ${f#/}: $err"
	done <<< "$scripts"
	if [ -z "$bad" ]; then
		syntax="$syntax| $v | $count | all pass |
"
		echo "$v: sh -n, $count scripts: all pass"
	else
		failed=1
		syntax="$syntax| $v | $count | fail:$(echo "$bad" | wc -l) |
"
		echo "$v: sh -n failed:$bad"
	fi
done

{
	echo '# BusyBox under qemu-arm against the Stock firmware'"'"'s 1.20.2'
	echo
	echo "$(date -u '+%Y-%m-%d %H:%M') UTC, qemu-busybox.sh, $(qemu-arm-static --version | head -1)."
	echo
	echo '| Variant | Cases | Same as 1.20.2 | Expected differences | Unexpected differences |'
	echo '|---|---|---|---|---|'
	printf '%s' "$summary"
	echo
	echo '## Expected differences'
	echo
	for name in "${!expected[@]}"; do echo "- \`$name\`: ${expected[$name]}"; done | sort
	echo
	echo '## Deferred to the device script'
	echo
	echo '- `mount -o bind`, `mount -o loop`, `umount`: a container cannot mount. device-busybox.sh runs them on the device (2026-12-04, O2: bind passed; loop skipped, the kernel has no loop driver). Here only the listing, `mount | grep`, is compared.'
	echo
	echo '## sh -n on every script under static/'
	echo
	echo '| Variant | Scripts | Result |'
	echo '|---|---|---|'
	printf '%s' "$syntax"
	echo
	echo '## Cases'
	echo
	echo 'Every case, by name; the command lines are in qemu-busybox.sh. A case not in a variant'"'"'s <variant>-diff.txt gave 1.20.2'"'"'s output and status.'
	echo
	for i in "${!cases[@]}"; do printf '`%s` ' "${names[$i]}"; done
	echo
	echo
	echo '## What 1.20.2 printed in the cases added since 2026-12-01'
	for i in "${!cases[@]}"; do
		case ${names[$i]} in rm | mount | ps | top | pgrep | pkill | killall) ;; *) continue ;; esac
		echo
		echo "### ${names[$i]} (rc=$(cat "/tmp/qemu-busybox/r/stock/$i.rc"))"
		echo
		echo '```'
		cat "/tmp/qemu-busybox/r/stock/$i.out"
		echo '```'
	done
} > "$out/report.md"

exit "$failed"
