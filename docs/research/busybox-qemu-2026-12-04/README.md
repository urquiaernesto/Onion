# BusyBox 1.38.0 under qemu-arm against the Stock firmware's 1.20.2, 2026-12-04

The compatibility battery of #130, `third-party/busybox/build-busybox.sh
--battery --all` (the build runs it too), on the six variants of #133, each
against the device's own `/bin/busybox` 1.20.2 (md5
`3038fe4a6ea146f660b42f5813a5b6f6`, not committed), both under qemu-arm with
the device's glibc 2.28. It extends the 2026-12-01 run
([busybox-upgrade-docker-test.md](https://github.com/urquiaernesto/Onion/blob/research/console-2026-12-01/docs/research/busybox-upgrade-docker-test.md)),
which compared Alpine's 1.37.0 instead of our build. Full report:
[report.md](report.md); the cases that differ, both outputs:
[O2-diff.txt](O2-diff.txt) (the other five variants' are the same).

## Results

| Check | Result |
| --- | --- |
| 70 cases, every variant | 66 identical to 1.20.2, 4 expected differences, 0 unexpected |
| `sh -n` with each variant's shell, 280 scripts under `static/` (`*.sh` and any whose first line names sh, ash or bash) | all pass |

The expected differences, the same four for every variant:

| Case | Difference | Matters? |
| --- | --- | --- |
| `sed-E-strip`, `sed-E-disc` | 1.20.2 has no `sed -E` | A fix: `cue_gen.sh` calls `sed -E`, broken on the device today |
| `timeout` | 1.20.2 wants `timeout -t SECS` | No script calls `timeout` |
| `xargs-I` | 1.20.2 has no `xargs -I` | No script uses it |

Each of the four is pinned to what 1.38.0 must print and return there, so a
variant that differs from that fails the run as an unexpected difference.
`xargs-head` discards `xargs`'s stderr: when `head` closes the pipe first,
1.38.0's `xargs` may report its child's SIGPIPE there, which 1.20.2 never does.

## Compared with 2026-12-01

- The two harness artefacts are gone: both binaries run in a fresh fixture
  at the same path, so `realpath` and `pwd` agree.
- `df .` no longer differs: 1.20.2 found the mount point this time (in the
  2026-12-01 container it could not, an artefact of that container).
- The first run's cases that mixed an expected difference with other forms
  are split, so an expected difference cannot hide another.

## Added since 2026-12-01

- `rm`: files, a missing file with and without `-f`, `-rf` on a folder, a
  glob, several at once, a folder without `-r`.
- `ps`: the three forms of `static/`: `ps | grep X | grep -v grep` (running?),
  `ps | grep bftpd | grep -v grep | awk '{for(i=4;i<=NF;++i) printf $i" "}'`
  (the command, from field 4), `ps -e | grep "[w]pa_supplicant" | awk
  'NR==1{print $1}'` (the pid); and the headers, and the USER field.
- `top`: no script under `static/` calls it. Checked: the pid first and the
  command last on a process's line, and the number of columns. The header
  names one column differently (1.20.2 `VSZ %VSZ`, 1.38.0 `RSS %RSS`, as the
  device run showed): nothing reads it.
- `pgrep`, `pkill`, `killall` on processes the battery starts itself, in the
  forms of `static/`: by name, `-f`, `-9`, `-2`, `-3`, `-SIGUSR1`, `-q`, and
  with no match.
- `mount`: the listing only (`mount | grep`). Mounting and unmounting are
  deferred to `device-busybox.sh`, which a container cannot replace: its run
  of 2026-12-04 passed `mount -o bind` and `umount` with O2; `mount -o loop`
  was skipped, the device's kernel has no loop driver
  ([busybox-device-2026-12-04](../busybox-device-2026-12-04/README.md)).

## Not covered

- What a script does with the hardware or the network, and the scripts run
  end to end.
