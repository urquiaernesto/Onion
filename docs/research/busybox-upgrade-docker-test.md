# Would Onion's scripts run on a current BusyBox? The development-machine half of the test

Run on 2026-12-01 in the toolchain image, both binaries under `qemu-arm`. The half that needs the device (screens, wifi, the boot scripts) is not done.

- **Old:** the device's own `/bin/busybox`, copied from the driver's Miyoo Mini Plus (1.20.2, built 2019-06-02, md5 `3038fe4a6ea146f660b42f5813a5b6f6`).
- **New:** BusyBox 1.37.0, static, from Alpine's `busybox-static-1.37.0-r32` package for `armv7`, checked against the package index. A stand-in for the test: the real change would build BusyBox from source with a configuration of our own.
- Scripts, outputs and applet lists: `busybox-test-2026-12-01/`. The binaries are not in the repo.

## Results

| Check | Result |
| --- | --- |
| Syntax (`sh -n`) of the 263 scripts under `static/` | 263 pass with both |
| Applets | old 352, new 305. 77 of the old ones are missing in Alpine's build, 30 are new |
| Missing applets that Onion calls | `tcpsvd` and `ftpd` (the netplay scripts start an FTP server with them, 5 scripts), `telnetd` (the telnet service) |
| 58 command lines written from the forms the scripts use, run with both | 51 identical, 7 differ |

The 7 that differ:

| Case | What differs | Matters? |
| --- | --- | --- |
| `sed -E` (2 cases) | 1.20.2 refuses `-E` ("invalid option"), 1.37.0 accepts it | **A bug today**: `static/build/.tmp_update/script/cue_gen.sh:23,26` uses `sed -E`. Confirmed on the device: `echo abc \| sed -E ...` fails there. The new BusyBox fixes it |
| `timeout` | 1.20.2 wants `timeout -t SECS PROG`, 1.37.0 wants `timeout SECS PROG` | no script calls `timeout` |
| `xargs -I` | 1.20.2 has no `-I` | no script uses it |
| `realpath`, `pwd` (2 cases) | only the test's own folder names | no: an artefact of the harness |
| `df .` | 1.20.2 cannot find the mount point of a tmpfs under qemu | no: an artefact of the emulation |

## What this says

- No script of Onion's stops working because of the newer shell or the newer versions of `sed`, `grep`, `awk`, `find`, `sort`, `cut`, `tr`, `stat`, `unzip`, `date` in the forms tested. One script that is broken today starts working.
- A ready-made BusyBox is not enough. Its build decides which applets exist, and Alpine's leaves out three that Onion uses. The change has to build BusyBox with every applet the firmware's has, or keep the firmware's as the fallback for the ones it lacks.
- That second point decides how it is installed. Bind-mounting the new binary over `/bin/busybox` makes every missing applet fail; putting a folder of the new applets first in `PATH` leaves the firmware's in place for the rest.

## Not covered

- The `rm` applet: the cases that delete were left out of the battery.
- Anything a script does with the hardware, the network, `mount`, or processes (`killall`, `pkill`, `pgrep`, `ps`, `top`), and the output formats of `ps` and `top`, which several scripts parse.
- The scripts were checked for syntax and by sample command lines, not run end to end.
- The boot path, which runs before Onion can put another BusyBox in front.
