# BusyBox 1.38.0 on the device, 2026-12-04

The run of `third-party/busybox/device-busybox.sh` on the Miyoo Mini Plus
(Stock firmware) for #133. Its full report is
[report-20261204-142519.md](report-20261204-142519.md); the raw measurements,
one line per command (`M <round> <variant> <command> <user+sys s> <wall s>
<max RSS KB> <exit status>`), are
[measurements-20261204-142519.txt](measurements-20261204-142519.txt).

## Winner: O2

Five rounds of the battery (sed, grep, awk, find, sort, cut) per variant.
CPU time and wall-clock time are the median over the rounds of the whole
battery; max RSS is the largest of any command.

| Variant | CPU time (s) | Wall-clock time (s) | Max RSS (KB) | Size (bytes) |
|---|---|---|---|---|
| **O2** | **2.13** | **2.43** | **2672** | **1322276** |
| O2-lto | 2.13 | 2.43 | 2780 | 1326348 |
| Os-lto | 2.22 | 2.65 | 2908 | 1170752 |
| Os | 2.26 | 2.56 | 2780 | 1166680 |
| O3-lto | 2.32 | 2.66 | 2844 | 1764612 |
| O3 | 2.33 | 2.67 | 2856 | 1666336 |

The rule: the least CPU time wins; of the variants within 3 % of it, the
least maximum RSS; of those still tied, the smallest binary. O2 and O2-lto
share the least CPU time (2.13 s; the band reaches 2.19 s, so no other variant
is in it), and O2 has the lower maximum RSS, 2672 KB against 2780 KB: **O2,
decided by least maximum RSS within 3 % of the least CPU time**.

O2 is now the recipe's shipped build: `build-busybox.sh` builds it alone by
default, and `build-busybox.sh --all` builds the six variants for a rerun.

The O2 measured here has md5 `825ead888af346805cb4b10828b77ffb`. The O2 that
ships in `.tmp_update/bin/busybox` has md5 `bb4de23785b32c1abc0f806b7f2a3432`:
the build now pins its date (`SOURCE_DATE_EPOCH`), so that two builds are byte
for byte the same, and the shipped binary is such a build. The two differ only
in the build date of the banner (`BusyBox v1.38.0 (<date>)`, in `.rodata`) and
in the BuildID note that hashes it. Their `.text`, `.data`, every other
section, the section headers and the disassembly are identical, so the
measurements hold for the shipped binary.

## Functional cases, run with O2

Every case passed but one skip:

- rm, mount-bind, ps, top, pgrep, pkill, killall, ftpd (under tcpsvd),
  telnetd and the final stop: pass.
- mount-loop: skip. The Stock kernel has no loop driver (no `loop` in
  `/proc/devices`), so there is nothing to test it against; this is the
  device's kernel, not BusyBox.

One difference that is not a failure: 1.38.0's `top -b` shows the columns
`RSS %RSS` where the Stock firmware's 1.20.2 shows `VSZ %VSZ`. No script in
`static/` calls `top`, so nothing reads those columns.

## The device afterwards

Left as found: the run removed `/tmp/device-busybox` and checked that no
folder, mount, loop device or process of it remained. It writes nowhere
else, so the Stock firmware and Onion's files are unchanged.
