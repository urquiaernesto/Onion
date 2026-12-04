#!/bin/bash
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

case ${1:-} in
	--select)
		pick "$2"
		exit
		;;
esac
