#!/bin/bash
# The checks every Core built for the device must pass.
#
#   check-core.sh <core.so> [<symbol>...]
#
# Prints one line per check, `ok` or `FAIL`, and exits non-zero when any
# fails. Each <symbol> must be defined in the Core: the units a build is
# expected to carry, such as the ARM assembly CPU cores.

# Not -e: every check runs and reports, even after one has failed.
set -uo pipefail

so=$1
shift
cross=arm-linux-gnueabihf-
failed=0

result() {
	if [ "$1" = ok ]; then
		echo "ok - $2"
	else
		echo "FAIL - $2"
		failed=1
	fi
}

# The device's Cortex-A7. GCC records -march=armv7ve as Tag_CPU_name "7VE"
# in an object, but the link merges in glibc's crt files, built for
# armv7-a, and the Core says "7-A": the two extensions that make up 7VE,
# integer divide and Virtualization, are what tells it apart.
attributes=$("${cross}readelf" -A "$so")
cpu=ok
for tag in 'Tag_CPU_arch: v7$' 'Tag_FP_arch: VFPv4' 'Tag_Advanced_SIMD_arch: NEON' \
	'Tag_DIV_use: Allowed' 'Tag_Virtualization_use: .*Virtualization'; do
	grep -q "$tag" <<< "$attributes" || cpu=fail
done
result $cpu "CPU: ARMv7 with divide and Virtualization (7VE), VFPv4, NEON"

# newest <prefix>: the newest symbol version named <prefix>_x.y[.z] that the
# Core needs, or nothing.
versions=$("${cross}objdump" -T "$so") || result fail "objdump -T could not read the Core"
newest() {
	grep -o "\b$1_[0-9][0-9.]*" <<< "$versions" | sed "s/^$1_//" |
		awk -F . '{ printf "%05d%05d%05d %s\n", $1, $2, $3, $0 }' | sort | tail -1 | cut -d' ' -f2
}

# at_most <version> <limit>: whether version x.y.z is no newer than the limit.
at_most() {
	[ -z "$1" ] && return 0
	awk -v v="$1" -v l="$2" 'BEGIN {
		split(v, a, "."); split(l, b, ".")
		for (i = 1; i <= 3; i++) if (a[i] + 0 != b[i] + 0) exit !(a[i] + 0 < b[i] + 0)
	}'
}

# The device has glibc 2.28 and GCC 8.1's libstdc++.so.6.0.25.
glibc=$(newest GLIBC)
if at_most "$glibc" 2.28; then
	result ok "glibc: needs ${glibc:-none}, the device has 2.28"
else
	result fail "glibc: needs $glibc, the device has 2.28"
fi
glibcxx=$(newest GLIBCXX)
if at_most "$glibcxx" 3.4.25; then
	result ok "libstdc++ symbols: needs ${glibcxx:-none}, the device has 3.4.25"
else
	result fail "libstdc++ symbols: needs $glibcxx, the device has 3.4.25"
fi

# A C++ Core carries its own libstdc++ (-static-libstdc++), so that it never
# depends on the device's.
needed=$("${cross}readelf" -d "$so")
if grep -q 'NEEDED.*libstdc++' <<< "$needed"; then
	result fail "libstdc++ linked statically: the Core needs libstdc++.so"
else
	result ok "libstdc++ linked statically, or not used"
fi

defined=$("${cross}nm" "$so" 2> /dev/null | awk 'NF == 3 { print $3 }')
for symbol in "$@"; do
	if grep -qx "$symbol" <<< "$defined"; then
		result ok "unit $symbol"
	else
		result fail "unit $symbol: not defined"
	fi
done

exit $failed
