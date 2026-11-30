# Manual session of `setState`

On the Miyoo Mini Plus with the build installed. It covers what the development machine cannot: that MainUI opens where the state says, and the order of the apps on the SD card's FAT32.

From a remote shell, with MainUI on screen. `setState` is `/mnt/SDCARD/.tmp_update/bin/setState`.

Where a step says **as an app**, the command has to run the way the Expert shortcut runs it, between MainUI closing and starting again, so that MainUI reads the state on its way in: `echo '<command>' > /tmp/cmd_to_run.sh; killall MainUI`. Never `killall -9`: MainUI then hangs and the device needs a reboot.

- [ ] `setState; echo $?` prints the two usage lines and `1`.
- [ ] `setState 3; cat /tmp/state.json` prints one line that ends in `{"title":2,"type":1,"currpos":0,"pagestart":0,"pageend":7}]}`.
- [ ] `setState 3` as an app: MainUI opens on the Games tab.
- [ ] `setState 5` as an app: MainUI opens on the Apps tab with the first app selected.
- [ ] `setState 5 Tweaks` (or the folder name of another installed app, as `ls /mnt/SDCARD/App` shows it) as an app: MainUI opens on the Apps tab with that app selected.
- [ ] `setState 5 nowhere; echo $?` prints `0`, and `setState 5 nowhere` as an app opens MainUI on the Apps tab with the first app selected.
- [ ] `setState 2; setState 0; ls /tmp/state.json` says there is no such file.
- [ ] `setState 0` as an app: MainUI opens on the main menu.
- [ ] In Tweaks, show the Recents and Expert tabs. `setState 1; cat /tmp/state.json` still starts with `{"list":[{"title":157,"type":0,"currpos":0,"pagestart":0,"pageend":3}`: the settings do not change what it writes.
- [ ] In Tweaks, set the startup tab to Games and reboot: the device starts on the Games tab. Set it back afterwards.
- [ ] With the Expert shortcut app installed, opening it brings up the Expert tab.
