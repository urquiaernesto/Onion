# Onion carries its own BusyBox in front of the Stock firmware's

The Stock firmware's BusyBox is 1.20.2, from 2019, and it already breaks one of Onion's scripts: `cue_gen.sh` uses `sed -E`, which that version refuses. Onion now ships its own BusyBox, built from source for the Cortex-A7, as `.tmp_update/bin/busybox`. At boot, `runtime.sh` creates its applet links in `/tmp/applets` and puts that folder first in `PATH`. Nothing is written to the Stock firmware. Every applet the new build lacks still resolves to the Stock firmware's, and the Stock firmware's boot and MainUI keep their own BusyBox. The scripts keep `#!/bin/sh`, so the Stock firmware's shell still reads them and only the commands they call are new.

## Considered Options

- **Bind-mount the new binary over `/bin/busybox`.** Rejected: it changes what MainUI and the Stock firmware run too, and an applet the new build lacks would fail with nothing to fall back on.
- **Applet links on the SD card.** Not possible: the card is FAT32, which has no symlinks or hard links. A wrapper script per applet would start an extra shell on every call.
- **Point the scripts' `#!` line at the new shell.** Rejected: 236 scripts would differ from Upstream and conflict at every Sync. The qemu test found no failure of the old shell, only of the old applets.
- **Use a ready-made build, such as Alpine's.** Rejected: its configuration leaves out `tcpsvd`, `ftpd` and `telnetd`, which Onion uses, and it is built for generic ARMv7.

## Consequences

- The applet links exist only once `runtime.sh` has run. Anything that runs before that line, or outside Onion's `PATH`, gets the Stock firmware's applets.
- An ssh shell set up with `script/init_env.sh`, as Onion's ssh docs advise, still gets the Stock firmware's 1.20.2 applets: that script puts `.tmp_update/bin` in `PATH` but not `/tmp/applets`.
- When `busybox --install` fails, boot goes on with the Stock firmware's applets and the error is written to `.tmp_update/logs/busybox_links.log`.
- Onion's own tools win over an applet of the same name: no link is made for a name already in `.tmp_update/bin` (Onion's `wget`, for one).
- Built-ins of the old shell (`echo`, `test`, `[`, `printf`, `read`) keep their 1.20.2 behaviour.
- The configuration carries every applet of the Stock firmware's BusyBox that still exists in current BusyBox, so a script never silently gets an old applet that the new build could have provided.

## Before it ships

- Do not ship this while a Parity comparison is in progress.
- When it ships, re-capture every Reference capture whose scripts call BusyBox applets, so that a Parity check never compares runs made with different BusyBox versions.
