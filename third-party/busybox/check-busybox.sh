#!/bin/bash
# The checks every BusyBox built for the device must pass.
#
#   check-busybox.sh <variant dir>
#
# Reads <variant dir>/busybox and <variant dir>/compile-lines.txt, as
# build-busybox.sh leaves them, and the lists next to this script. Prints one
# line per check, `ok` or `FAIL`, then `end - every check ran` once the last
# has run, and exits non-zero when any fails. A tool that fails, as one that
# cannot read the binary, cuts the checks short there, with a FAIL and no
# last line.
#
# Runs in the recipe's image: it needs the cross binutils, and qemu-arm-static
# with the device's glibc in /usr/arm-linux-gnueabihf to ask the binary
# its applets.

# A check that fails is an `if`, which -e leaves alone: every check runs and
# reports, even after one has failed. A tool that fails is what -e stops at.
set -euo pipefail

here=$(dirname "$0")
here=$(cd "$here" && pwd)
dir=$1
bin=$dir/busybox
cross=arm-linux-gnueabihf-
failed=0

# The device's glibc.
device_glibc=2.28
# The services Onion starts, whatever the lists say.
services='tcpsvd ftpd telnetd'

# result, stop, unread and whether, and the two awk programs of the glibc
# check below, are copies of check-core.sh's (result, stop, unread, whether,
# newest and at_most) on integration/cores-1, which has not reached main:
# they are to become one with those when it lands.
result() {
	if [ "$1" = ok ]; then
		echo "ok - $2"
	else
		echo "FAIL - $2"
		failed=1
	fi
}

# stop <why>: the checks end here, with a FAIL and no last line: the ones
# that read the answer of a tool that failed would report on nothing.
stop() {
	result fail "$1"
	exit 1
}
trap 'stop "a tool failed at line $LINENO: the checks end here"' ERR

# unread <tool>: the tool could not read the binary.
unread() {
	stop "$1 could not read the binary"
}

# whether <command...>: the command's yes (0) or no (1). Any other status is
# a tool that failed, which is neither: the script stops there.
whether() {
	local status=0
	"$@" || status=$?
	[ "$status" -le 1 ] || stop "$1 failed with status $status: the checks end here"
	return "$status"
}

# The device's Cortex-A7, hard-float. GCC records -march=armv7ve as
# Tag_CPU_name "7VE" in an object, but the link merges in glibc's crt files,
# built for armv7-a, and the binary says "7-A": the two extensions that make
# up 7VE, integer divide and Virtualization, are what tells it apart.
# Tag_ABI_VFP_args is the hard-float calling convention.
attributes=$("${cross}readelf" -A "$bin") || unread 'readelf -A'
cpu=ok
for tag in 'Tag_CPU_arch: v7$' 'Tag_FP_arch: VFPv4$' 'Tag_Advanced_SIMD_arch: NEON' \
	'Tag_ABI_VFP_args: VFP registers' \
	'Tag_DIV_use: Allowed' 'Tag_Virtualization_use: .*Virtualization'; do
	whether grep -q "$tag" <<< "$attributes" || cpu=fail
done
result $cpu "CPU: ARMv7 with divide and Virtualization (7VE), VFPv4, NEON, hard-float"

# Dynamic, against the device's glibc: a static glibc breaks the name
# resolution of wget and nslookup (NSS).
needed=$("${cross}readelf" -d "$bin") || unread 'readelf -d'
if whether grep -q 'NEEDED.*\[libc\.so\.6\]' <<< "$needed"; then
	result ok "linked dynamically against libc.so.6"
else
	result fail "linked dynamically: the binary needs no libc.so.6"
fi

# The newest GLIBC_x.y[.z] symbol version the binary needs, or nothing. One
# awk, not a pipeline that starts with grep: a binary that needs no such
# version is answered by the check, not by grep's status.
versions=$("${cross}objdump" -T "$bin") || unread 'objdump -T'
glibc=$(awk '
	{
		line = $0
		while (match(line, "GLIBC_[0-9][0-9.]*")) {
			version = substr(line, RSTART + 6, RLENGTH - 6)
			# As a whole word: GLIBC_2.4, not the end of another name.
			if (RSTART == 1 || substr(line, RSTART - 1, 1) !~ /[A-Za-z0-9_]/) {
				split(version, part, ".")
				key = sprintf("%05d%05d%05d", part[1], part[2], part[3])
				if (key > newest_key) { newest_key = key; newest = version }
			}
			line = substr(line, RSTART + RLENGTH)
		}
	}
	END { print newest }' <<< "$versions")
# A dynamic binary always needs some version of glibc: none read is no
# evidence, and no pass.
if [ -z "$glibc" ]; then
	result fail "glibc: no GLIBC_ symbol version read, the device has $device_glibc"
elif whether awk -v v="$glibc" -v device="$device_glibc" 'BEGIN {
	split(v, a, "."); split(device, b, ".")
	for (i = 1; i <= 3; i++) if (a[i] + 0 != b[i] + 0) exit !(a[i] + 0 < b[i] + 0)
}'; then
	result ok "glibc: needs $glibc, the device has $device_glibc"
else
	result fail "glibc: needs $glibc, the device has $device_glibc"
fi

# Every applet of the Stock firmware's 1.20.2 that this version still has (all
# but dropped.txt's), and the services.
listed=$(qemu-arm-static -L /usr/arm-linux-gnueabihf "$bin" --list) || unread 'busybox --list'
# One line: how many are wanted, how many are missing, and the missing ones in
# the order of the 1.20.2 list.
applets=$(awk -v services="$services" '
	FILENAME == ARGV[1] { if (!/^#/) dropped[$0] = 1; next }
	FILENAME == ARGV[2] { if (!/^#/ && !($0 in dropped)) want[++n] = $0; next }
	{ have[$0] = 1 }
	END {
		count = split(services, service, " ")
		for (s = 1; s <= count; s++) {
			for (i = 1; i <= n && want[i] != service[s]; i++) ;
			if (i > n) want[++n] = service[s]
		}
		for (i = 1; i <= n; i++) if (!(want[i] in have)) { missing++; names = names " " want[i] }
		print n, missing + 0 names
	}' "$here/dropped.txt" "$here/applets-1.20.2.txt" - <<< "$listed")
read -r wanted missing missing_names <<< "$applets"
if [ "$missing" -eq 0 ]; then
	result ok "applets: all $wanted of 1.20.2 but dropped.txt's, with $services"
else
	result fail "applets: $missing missing: $missing_names"
fi

# Every compile and link line, as cc-wrapper logged it: the CPU flags are the
# last of their kind on the line, which is what GCC goes by, no -Ofast, and
# no flag of BusyBox's size tuning (size-tuning.txt) on a line whose last -O
# is -O2 or -O3. A list of no flags is no evidence: awk stops with 2.
counts=$(awk '
	FILENAME == ARGV[1] { if (!/^#/ && NF) { tuning[$1] = 1; flags++ } next }
	{
		march = mtune = mfpu = abi = mode = level = ""; ofast = tuned = 0
		for (i = 1; i <= NF; i++) {
			if ($i ~ /^-march=/) march = $i
			else if ($i ~ /^-mtune=/) mtune = $i
			else if ($i ~ /^-mfpu=/) mfpu = $i
			else if ($i ~ /^-mfloat-abi=/) abi = $i
			else if ($i == "-marm" || $i == "-mthumb") mode = $i
			else if ($i ~ /^-O/) { level = $i; if ($i == "-Ofast") ofast = 1 }
			else if ($i in tuning) tuned = 1
		}
		total++
		if (march != "-march=armv7ve" || mtune != "-mtune=cortex-a7" ||
			mfpu != "-mfpu=neon-vfpv4" || abi != "-mfloat-abi=hard" || mode != "-marm")
			lacking++
		fast += ofast
		if (level == "-O2" || level == "-O3") { speed++; crippled += tuned }
	}
	END {
		if (!flags) exit 2
		print total + 0, lacking + 0, fast + 0, speed + 0, crippled + 0
	}' "$here/size-tuning.txt" "$dir/compile-lines.txt")
read -r total lacking fast speed crippled <<< "$counts"
if [ "$total" -eq 0 ]; then
	result fail "compile lines: none logged"
else
	if [ "$lacking" -eq 0 ]; then
		result ok "compile lines: all $total carry the CPU flags"
	else
		result fail "compile lines: $lacking of $total lack the CPU flags"
	fi
	if [ "$fast" -eq 0 ]; then
		result ok "compile lines: none uses -Ofast"
	else
		result fail "compile lines: $fast of $total use -Ofast"
	fi
	if [ "$crippled" -eq 0 ]; then
		result ok "compile lines: none at -O2 or -O3 carries the size tuning"
	else
		result fail "compile lines: $crippled of $speed at -O2 or -O3 carry the size tuning"
	fi
fi

echo 'end - every check ran'
exit $failed
