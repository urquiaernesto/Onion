# Onion carries its own BusyBox in front of the Stock firmware's

The Stock firmware's BusyBox is 1.20.2, from 2019, and it already breaks one of Onion's scripts: `cue_gen.sh` uses `sed -E`, which that version refuses. Onion now ships its own BusyBox, built from source for the Cortex-A7, as `.tmp_update/bin/busybox`. At boot, `runtime.sh` creates its applet links in `/tmp/applets` and puts that folder first in `PATH`. Nothing is written to the Stock firmware. Every applet the new build lacks still resolves to the Stock firmware's.

The new BusyBox applies system-wide: everything Onion starts inherits that `PATH`, MainUI included (its `ifconfig`, `udhcpc`, `grep`, `sed` and `cut` come from the new build), and so does `sh` itself. A script run through a bare `sh`, as the startup and shutdown hooks are, is read by the new build's ash. A script run by its `#!/bin/sh` line still gets the Stock firmware's shell, so Onion's scripts keep that line unchanged. Only the Stock firmware's own boot, before `runtime.sh`, keeps the old BusyBox throughout. The O2 trial on the device (wifi, MainUI menus, the telnet and FTP toggles) found no problem with this, and #135 covers MainUI running under the new build.

## Considered Options

- **Bind-mount the new binary over `/bin/busybox`.** Rejected: it changes what the Stock firmware's own boot runs too, before Onion starts, and an applet the new build lacks would fail with nothing to fall back on.
- **Applet links on the SD card.** Not possible: the card is FAT32, which has no symlinks or hard links. A wrapper script per applet would start an extra shell on every call.
- **Point the scripts' `#!` line at the new shell.** Rejected: every script with that line would differ from Upstream and conflict at every Sync. The qemu test found no failure of the old shell, only of the old applets.
- **Use a ready-made build, such as Alpine's.** Rejected: its configuration leaves out `tcpsvd`, `ftpd` and `telnetd`, which Onion uses, and it is built for generic ARMv7.

## Consequences

- The applet links exist only once `runtime.sh` has run. Anything that runs before that line, or outside Onion's `PATH`, gets the Stock firmware's applets.
- An ssh shell set up with `script/init_env.sh`, as Onion's ssh docs advise, still gets the Stock firmware's 1.20.2 applets: that script puts `.tmp_update/bin` in `PATH` but not `/tmp/applets`.
- The links folder is made afresh at every run of `runtime.sh`, in a staging folder next to `/tmp/applets` that takes its place only after every check passed, so `/tmp/applets` is never partial and a failed run leaves it as it was. It goes into `PATH` only when every applet `busybox --list` names got its link. A failing or partial install (BusyBox's `--install` skips a link it cannot make, says so on stderr and still exits 0) leaves boot on the Stock firmware's applets, and its error is written to `.tmp_update/logs/busybox_links.log`. So is a `busybox --list` that fails or names nothing, and a link of an Onion tool that cannot be removed. A link left from an earlier good run never outlives the next good one, and a links folder that is a symlink is removed, never followed. A `PATH` inherited from an earlier run of `runtime.sh` loses `/tmp/applets` first, under any spelling of it (a `//` or `/./` in it, a trailing `/` or `/.`), so the folder is in `PATH` only after this run's install succeeded.
- Onion's own tools win over an applet of the same name: no link is made for a name already in `.tmp_update/bin` (Onion's `wget`, for one).
- In a script the kernel starts by its `#!/bin/sh` line, the built-ins of the old shell (`echo`, `test`, `[`, `printf`, `read`) keep their 1.20.2 behaviour. In a script run through a bare `sh`, they are the new ash's.
- The configuration carries every applet of the Stock firmware's BusyBox that still exists in current BusyBox, so a script never silently gets an old applet that the new build could have provided.

## Before it ships

- Do not ship this while a Parity comparison is in progress.
- When it ships, re-capture every Reference capture whose scripts call BusyBox applets, so that a Parity check never compares runs made with different BusyBox versions.
