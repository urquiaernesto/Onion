# Manual session of `read_uuid`

On the Miyoo Mini Plus with the build installed, from a remote shell. It covers what the development machine cannot: the device's own `riu_r`, and the scripts that name files after the serial number.

- [ ] `for r in 18 17 16; do /config/riu_r 20 $r; done` prints, for each register, its value on the second line as `0x` and four hex digits. Write the three values down: the Port is checked against them, and they must fit the C's buffer (see `intended-differences.md`).
- [ ] `read_uuid; echo $?` prints one line, the three values in that order without their `0x`, then `0`.
- [ ] It equals what `for r in 18 17 16; do /config/riu_r 20 $r | awk 'NR==2'; done | tr -d '\n' | sed 's/0x//g'` prints.
- [ ] `cat /tmp/deviceSN; echo` prints the same serial number: `runtime.sh` wrote it at boot with the Port.
- [ ] `ls /mnt/SDCARD/.tmp_update/config/system/` lists `<serial>.json`, the file the device had before the build was installed, and a setting changed in Tweaks before the update is still as it was.
- [ ] Change a setting in Tweaks, shut down from the menu and start again: the setting is kept, and `<serial>.json` is still the only settings file of the device in that folder.
