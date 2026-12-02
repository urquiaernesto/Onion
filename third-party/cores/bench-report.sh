#!/bin/bash
# Summarises a device session of device-bench.sh, per variant and game.
#
#   bench-report.sh <results.csv>
#
# Leaves out round 1, the warm-up. Prints, per variant and game: the runs
# counted, the median CPU time (ticks of 10 ms) and wall time (cs), the
# highest peak memory (kB), the CPU time against A's in percent, the runs
# that did not exit 0 or did not load their savestate, and the clocks the
# runs reported (MHz).

set -euo pipefail

awk -F , -v OFS=, '
	function median(list,    v, n, i, j, t) {
		n = split(list, v, " ")
		for (i = 2; i <= n; i++)
			for (j = i; j > 1 && v[j - 1] + 0 > v[j] + 0; j--) { t = v[j]; v[j] = v[j - 1]; v[j - 1] = t }
		return n % 2 ? v[(n + 1) / 2] : int((v[n / 2] + v[n / 2 + 1]) / 2)
	}
	NR == 1 || $2 == 1 { next }
	{
		key = $3 SUBSEP $4
		if (!(key in runs)) order[++keys] = key
		runs[key]++
		cpu[key] = cpu[key] " " $7
		wall[key] = wall[key] " " $6
		if ($8 + 0 > peak[key] + 0) peak[key] = $8
		if ($5 != 0 || $11 == "failed") failed[key]++
		if (index(" " mhz[key] " ", " " $9 " ") == 0) mhz[key] = (mhz[key] == "" ? $9 : mhz[key] " " $9)
	}
	END {
		print "variant", "game", "runs", "cpu_ticks", "wall_cs", "peak_kb", "cpu_vs_A_pct", "failed", "mhz"
		for (k = 1; k <= keys; k++) {
			key = order[k]
			split(key, part, SUBSEP)
			c = median(cpu[key])
			a = ("A" SUBSEP part[2]) in cpu ? median(cpu["A" SUBSEP part[2]]) : 0
			pct = a ? sprintf("%.1f", (c - a) * 100 / a) : "-"
			print part[1], part[2], runs[key], c, median(wall[key]), peak[key] + 0, pct, failed[key] + 0, mhz[key]
		}
	}' "$1"
