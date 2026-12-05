# Making a RetroArch savestate on the Miyoo Mini Plus with a shipped Core, over wifi

Proven 2026-12-02 on the driver's Miyoo Mini Plus (Onion 4.4.0.1, RetroArch 1.22.2 `onion_ra_version 1.22.2-1`, device at 192.168.86.79) with Mortal Kombat II (32X) and the shipped `picodrive_libretro.so`. Result: `/mnt/SDCARD/Saves/CurrentProfile/states/PicoDrive/Mortal Kombat II.state1`, md5 `ff6ef70d6d574d22a47b07b953329a0a`, copied to the Mac.

The device-side scripts are next to this file: `runner.sh`, `ss.cfg` and `k.sh`. The MK2-only `nav.sh` and `fight.sh` of sections 3 and 4 were not kept; those sections say what they did. `third-party/cores/device-bench.sh` launches RetroArch the way `runner.sh` does (section 0), and `third-party/cores/device-smoke.sh` proves that launch on the device.

## 0. Summary: what works and what does not

| Step | Works | Does not work / gotcha |
|---|---|---|
| Launch | `runner.sh`: SIGSTOP `runtime.sh`, SIGTERM MainUI (it exits in 1–2 s), run `retroarch` ourselves, SIGCONT `runtime.sh` when RetroArch ends. `runtime.sh` then restarts MainUI itself | **device-bench.sh's launch (SIGSTOP MainUI and run RetroArch next to it) hangs forever**: RetroArch's SDL blocks in `ioctl(tty, VT_WAITACTIVE)` (the syscall reads `0x5607`) because the stopped MainUI owns the active VT (tty2) and never releases it. Briefly resuming MainUI does not help. `device-bench.sh` launched that way until the retrospective of `cores-1`; it now launches as `runner.sh` does. The MMA buffers were not the problem. Onion's own game launch (`/tmp/cmd_to_run.sh`) is not usable either: `launch_game` runs `killall -9 dropbear` (no `.keepServicesAlive` on this card), and it rewrites `retroarch.cfg` and logs play activity |
| Buttons | `k.sh` writes to `/dev/input/event0`; RetroArch sees it (sdl_dingux, through the tty) | Use `HOLD=0.3`. MK2 drops some presses anyway (see section 4), so check every press with a screenshot or a pixel |
| Screen | `shot.sh` (the framebuffer) works while RetroArch runs (single buffer, pan 0) | `/dev/fb0` is **rotated 180°**: screen (x,y) is at fb (639-x, 479-y), with bytes in B,G,R,A order. `shot.sh`/`frames` already turn it upright |
| Save | UDP network command `SAVE_STATE` with Onion's `sendUDP` (`/mnt/SDCARD/.tmp_update/bin/sendUDP`); `network_cmd_enable` is already `true` in Onion's cfg | **`state_slot = "1"` in an appendconfig is ignored** (`GET_STATE_SLOT` says 0). Send `STATE_SLOT_PLUS` once after the start and check it with `sendUDP -r 64 GET_STATE_SLOT`, which should print `GET_STATE_SLOT 1`. The hotkey route was not needed (`input_save_state_btn = 13` needs the hotkey-enable button 14 held too) |
| Exit | `sendUDP QUIT`: RetroArch exits in under 1 s, and the runner resumes `runtime.sh`, which brings MainUI back in about 2–3 s | `RESET` (UDP) resets the Core, but MK2 then came back to its continue screen. Do not use it to restart a game |

## 1. One-time setup per session (Mac)

```sh
# from the root of the repository
D=$PWD/docs/research/device-access     # dev.sh, shot.sh, k.sh, runner.sh, ss.cfg
export FRAMES=$PWD/target/release/frames
# push the scripts (COPYFILE_DISABLE stops macOS tar adding ._ files)
B=$(cd $D && COPYFILE_DISABLE=1 tar czf - runner.sh ss.cfg k.sh | base64 | tr -d '\n')
$D/dev.sh "mkdir -p /tmp/ss && cd /tmp/ss && echo $B | base64 -d | tar xzf - && cp /mnt/SDCARD/Saves/CurrentProfile/config/PicoDrive/PicoDrive.opt core.opt"
```

`dev.sh` finds the device, runs one command and kills the session after 40 s (`README.md` here). The whole push is about 3 KB. For another Core, copy that Core's own `.opt` from `/mnt/SDCARD/Saves/CurrentProfile/config/<Core name>/<Core name>.opt` to `/tmp/ss/core.opt`; for a Core with no `.opt`, leave out the `core_options_path` line. Record the md5 of the `.opt` and of `/mnt/SDCARD/RetroArch/.retroarch/retroarch.cfg` (it was `201c953e2be314ce58fb4cb5c0049a1f`) before you start, then check them again at the end. Both were unchanged.

`ss.cfg`, appended with `--appendconfig`, changes nothing persistent. Why each line:

```
state_slot = "1"                      # ignored by 1.22.2: use STATE_SLOT_PLUS
savestate_auto_index = "false"        # Onion has true: the save would go to the next free slot
savestate_auto_save = "false"         # no .state.auto on exit (it would auto-resume the driver's game)
savestate_auto_load = "false"
savestate_thumbnail_enable = "false"
network_cmd_enable = "true"
network_cmd_port = "55355"
config_save_on_exit = "false"
history_list_enable = "false"
content_runtime_log = "false"
content_runtime_log_aggregate = "false"
cache_directory = "/tmp/ss/cache"      # Onion's is empty
savefile_directory = "/tmp/ss/saves"   # keeps the .srm (MK2 writes 16 KB) off the card
screenshot_directory = "/tmp/ss/shots"
global_core_options = "true"
game_specific_options = "false"
core_options_path = "/tmp/ss/core.opt" # byte-for-byte copy of Onion's .opt, so the Core cannot write to the real one
user_language = "0"
```

`savestate_directory` and `sort_savestates_enable = true` stay as Onion has them, so the state lands where Onion would put it. RetroArch still reads Onion's overrides `config/<Core>/<Core>.cfg` and `config/<Core>/<ROM dir>.cfg`; only read, never written.

## 2. Start one game with one shipped Core (about 15 s)

```sh
$D/dev.sh 'LIMIT=900 setsid nohup sh /tmp/ss/runner.sh /mnt/SDCARD/RetroArch/.retroarch/cores/picodrive_libretro.so "/mnt/SDCARD/Roms/THIRTYTWOX/Mortal Kombat II.7z" > /tmp/ss/runner.out 2>&1 < /dev/null & sleep 14; cat /tmp/ss/runner.log; U=/mnt/SDCARD/.tmp_update/bin/sendUDP; $U STATE_SLOT_PLUS; sleep 1; $U -r 64 GET_STATE_SLOT & sleep 2; kill $! 2>/dev/null'
```

Expected output: `runtime.sh 780 stopped`, `MainUI … ended after 1s`, `retroarch … started`, `GET_STATE_SLOT 1`. `sendUDP -r 200 GET_STATUS` prints `GET_STATUS PLAYING mega_drive,Mortal Kombat II,crc32=773c0a85`.

- `setsid nohup` is required: the runner must survive the ssh session and the wifi drops.
- `LIMIT` is a watchdog. After `LIMIT` seconds the runner sends `QUIT`, then SIGTERM 10 s later and SIGKILL 20 s later, and resumes `runtime.sh` in every case. It fired once by accident, at 900 s, and it brought MainUI back cleanly. Give it enough time for the work (navigation took me about 25 minutes, so use about 1500), but not much more: while RetroArch runs, MainUI is not there.
- The runner launches the way `runtime.sh` does: `cd /mnt/SDCARD/RetroArch`, `HOME=/mnt/SDCARD/RetroArch`, `LD_PRELOAD=/mnt/SDCARD/miyoo/lib/libpadsp.so`, Onion's `LD_LIBRARY_PATH`, `./retroarch -v` (on the Miyoo Mini Plus this is bind-mounted to `retroarch_miyoo354`). The log is in `/tmp/ss/ra.log`. There was no `cpuclock.txt` in the Core's config folder or in `./`, so RetroArch-patch left the clock alone (the log has `[CPU]: Path not found` twice).
- `MainUI` ignores SIGINT when `runtime.sh` starts it (`SigIgn 0x2006`), so `pkill -2` (app_sorter.sh) does nothing. It catches SIGTERM and exits in about 1 s. The runner falls back to SIGKILL after 5 s, which is what keymon's `kill_mainUI()` sends.

**State folder and file name, for any Core:** read them from the log, which states them before the game runs:
`grep 'Redirecting save state' /tmp/ss/ra.log` gives `"/mnt/SDCARD/Saves/CurrentProfile/states/<library_name>/<content name>.state"`. Slot 1 is the same path with `1` appended (`.state1`). `<library_name>` is the Core's own name (`PicoDrive`, also `corename` in `cores/<core>_libretro.info`). The folder is created when RetroArch starts. `<content name>` is the archive's base name for a `.7z` or `.zip` (`Mortal Kombat II`), not the name of the file inside it. RetroArch compresses the file (`savestate_file_compression = true`, Onion's setting): MK2's state is 678 544 bytes and the file is about 190 KB. It loads normally with `-e1`.

## 3. Press buttons and see the screen

```sh
$D/dev.sh 'HOLD=0.3 sh /tmp/ss/k.sh START; sleep 2'; $D/shot.sh name     # → $D/name.png (move it out of the repo)
$D/go.sh "START" 2 name        # press + wait + shot (uses /tmp/k.sh, so copy k.sh there too)
```

Keys: UP DOWN LEFT RIGHT A B X Y L1 R1 L2 R2 SELECT START. **Never MENU** (keymon acts on it). An ssh round-trip costs 2–4 s and `shot.sh` about 3–5 s, so anything that must happen at a precise moment has to run **on the device**, in a script started with `setsid nohup`, that watches pixels, as `nav.sh` and `fight.sh` do:

```sh
pan() { cut -d, -f2 /sys/class/graphics/fb0/pan; }
px()  { dd if=/dev/fb0 bs=4 skip=$((($(pan) + 479 - $2) * 640 + 639 - $1)) count=1 2>/dev/null | hexdump -e '4/1 "%02x"'; }   # px X Y → bbggrraa
```

To find the signatures of a new game, sample pixels from upright `shot.sh` PNGs (RRGGBB there; on the device that pixel reads as BBGGRRff). Do not gzip whole frames on the device in a loop: each one takes about 2.5 s of CPU and slows the game. A raw `dd` of one frame (1.2 MB into /tmp) is cheap. Watch memory: about 8–24 MB was free.

## 4. Mortal Kombat II (32X): reaching the fight

The game's input is unreliable at the menus. The title logo ignores START. START during the attract demos or bios opens the Start/Options menu. On that menu a press counts only while the `>` cursor is drawn (it blinks); otherwise it is dropped or sends the game back to attract mode. DOWN is dropped the same way. `nav.sh` handles this: it presses START on anything else, and on the menu presses only while the cursor pixel (270,325) is `efefefff`. It stops when Liu Kang's green select box shows at (141,120), `00ff00ff`. It took 7–8 presses and about 30 s.

```sh
$D/dev.sh 'cd /tmp/ss; rm -f nav.log fight.log; (sh nav.sh && sleep 0.5 && HOLD=0.3 sh k.sh START && D=3.5 sh fight.sh) > auto.out 2>&1 < /dev/null & echo started'
until $D/dev.sh 'grep -q -E "^[0-9.]+ (done|no bars)" /tmp/ss/fight.log && echo FIN' 2>/dev/null | grep -q FIN; do :; done
$D/dev.sh 'cat /tmp/ss/nav.log /tmp/ss/fight.log'
```

`fight.sh` waits for P1's health bar, green `42ae42ff` at (150,46). The bars appear with "ROUND 1", and "FIGHT!!" follows about 1.3 s later. It waits `D` seconds more, sends `SAVE_STATE`, grabs `after.raw` 0.3 s later, then `p8 … p32.raw`. From the pick to the bars took 17–28 s. With `D=3.5` the save came at timer 97, about 2 s into round 1 (Liu Kang vs Sub-Zero; the opponent is random). The OSD "Saving state" is visible in `after.raw` but is not in the state. A version that waited for the timer area to change fired too early, at "FIGHT!!" itself, because other pixels in that area change.

**Limitation: there is not 30 s of fighting after the save.** With nobody pressing buttons, the CPU beats Liu Kang in about 8 s per round. From the save: round 1 until about +8 s, "Sub-Zero wins", round 2 from about +14 s to +24 s, then the continue screen ("PRESS START TO KONTINUE") by about +32 s. The 1800 frames after the state are all game screens, with no menus, but only about 15 s of them are actual fighting. I could not do better without input during the replay. Raising the difficulty is not possible either: I could not reach Options reliably (DOWN was dropped, then the menu reset).

Pulling the frames to the Mac:
```sh
$D/dev.sh 'echo BEGIN; gzip -1 -c /tmp/ss/after.raw | base64; echo END' | tr -d '\r' | sed -n '/^BEGIN$/,/^END$/p' | sed '1d;$d' | base64 -d | gunzip > after.fb
$FRAMES png --width 640 --height 480 --stride 2560 after.fb after.png
```

## 5. Save at the moment you choose (any game)

```sh
$D/dev.sh '/mnt/SDCARD/.tmp_update/bin/sendUDP SAVE_STATE'     # slot = current (make it 1 first, section 2)
$D/dev.sh 'ls -la /mnt/SDCARD/Saves/CurrentProfile/states/<Core>/; grep "Saving state" /tmp/ss/ra.log'
```

The log shows `[State] Saving state ".../Mortal Kombat II.state1", 678544 bytes.` A second save overwrites the file; the log then also shows `File already exists. Saving to backup buffer...` and a `Loading state` line, which is only RetroArch reading the old file into its undo buffer. The save takes well under a second. To keep a good state while you experiment, `cp` it to /tmp first.

## 6. Exit and give MainUI back (about 5 s)

```sh
$D/dev.sh '/mnt/SDCARD/.tmp_update/bin/sendUDP QUIT; i=0; while [ ! -f /tmp/ss/runner.done ] && [ $i -lt 20 ]; do sleep 1; i=$((i+1)); done; cat /tmp/ss/runner.log; sleep 3; pidof MainUI'
$D/dev.sh 'sh /tmp/ss/k.sh RIGHT'; $D/shot.sh mainui-right; $D/dev.sh 'sh /tmp/ss/k.sh LEFT'; $D/shot.sh mainui-left   # proves it responds
# copy the state off, then clean up:
$D/dev.sh 'echo BEGIN; base64 "/mnt/SDCARD/Saves/CurrentProfile/states/PicoDrive/Mortal Kombat II.state1"; echo END' | tr -d '\r' | sed -n '/^BEGIN$/,/^END$/p' | sed '1d;$d' | base64 -d > out.state1
$D/dev.sh 'rm -rf /tmp/ss /tmp/k.sh; ls /tmp'
```

If an ssh session drops during `QUIT`, the command may not have been sent. Check `runner.log` and send it again.

## 7. Recovery when something hangs

- **RetroArch hung or unresponsive:** `kill <ra pid>`, then `kill -9` after 5 s. The runner sees it exit and resumes `runtime.sh`. If you do nothing, the watchdog does the same at `LIMIT`.
- **The runner died, or `runtime.sh` is still stopped** (check with `grep State /proc/$(cat /tmp/ss/runtime.pid)/status`; `T` means stopped): `kill -CONT $(cat /tmp/ss/runtime.pid)`. `runtime.sh` then reaps the old MainUI, runs `freemma` and starts MainUI.
- **MainUI is visible but frozen**, or a `T` (stopped) MainUI was left behind by a device-bench-style run: `kill -CONT <pid>`. If the screen is still wrong, `kill <MainUI pid>`; `runtime.sh` restarts it.
- **Black screen and no RetroArch:** check `ps` for `runtime.sh` (`T` means stopped, see above) and for `MainUI`.
- **Device unreachable:** wifi drops come in bursts. Every `dev.sh` call ends after 40 s; retry. Everything that runs on the device was started with `setsid nohup`, so a dropped link cannot leave it half done, and the watchdog returns MainUI at `LIMIT` on its own.
- Last resort, with the driver: hold power. Nothing written to /tmp survives.

## 8. Side effects seen on the card (`find /mnt/SDCARD -newer`)

- The state file and its folder `states/PicoDrive/` (created at RetroArch start). These are intended.
- `Roms/recentlist-hidden.json`, `Themes/<theme>/skin/.batt-perc.png`, `Saves/Common/battery_logs/battery_logs.sqlite`. These are `runtime.sh`'s own work every time MainUI exits and starts (`check_hide_recents`, `mainUiBatPerc`) and batmon's. The recents file gained no MK2 entry: `history_list_enable` was off.
- Unchanged, checked by md5: `retroarch.cfg`, `PicoDrive.opt`, `PicoDrive.cfg`, `THIRTYTWOX.cfg`. `/tmp` gained only `prev_state`, which is written by `runtime.sh`.

## 9. Time

Push of the scripts: 5 s. Start: 15 s. MK2 from boot to the fighter select: about 30–60 s, with `nav.sh` doing the work. Pick to save: 20–30 s. Exit with MainUI back: 5 s. One clean pass: about 3 minutes. Each wifi round-trip: 2–4 s.
