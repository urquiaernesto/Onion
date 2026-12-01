# Reference captures taken on the device

Some C can only run on the Miyoo Mini Plus: the thirteen programs with a screen, `jpg2png` (the shipped prebuilt binary scales with the hardware), and the parts of `batmon` and `keymon` that can be scripted. Their Reference captures are taken there once, in one sitting, by one command. Each capture keeps the input state the program read, so a Port can later be rendered against the same inputs on the development machine. Spec #33, comment "Change of rhythm".

## The one command

```sh
PARITY_DEVICE=root@<address> tools/device/capture.sh
```

It reads every capture script (any mistake stops it before the device is touched), builds `frames` for the Mac, copies the harness and the scripts to `/tmp/onion-capture` on the device, then runs the scripts one by one over ssh and brings each capture back. At the end it prints how many cases were captured, skipped and failed.

To run one program or one case again: `tools/device/capture.sh tweaks` or `tools/device/capture.sh tweaks/system`. A case that fails or is skipped leaves its earlier capture untouched, so the command is safe to run again, whole or in part, as many times as needed.

## Before running it

- **Network.** The device is reachable from the development machine over Wi-Fi, by ssh as `root` with no password. That is how the device prototype (2026-11-29) and the captures of `pippi` (2026-11-30) were taken. On the device: Tweaks → Network: Wi-Fi on (MainUI's settings), then "SSH: Secure shell..." enabled, and inside it "Enable authentication" off: Onion then runs `dropbear -R -B`, which accepts `root` with an empty password. The address is the first line of Tweaks → Network. Check from the Mac: `ssh root@<address> true` must return at once without asking anything; the command uses `BatchMode`, so it never waits for a password.
- **Charger plugged in.** `chargingState` is captured only while charging (the script checks), and a full run is long.
- **At MainUI's main menu**, no game running, and nobody touching the device until the command ends. Set MainUI's auto sleep to never for the session.
- **Packages.** Activity Tracker and Battery Monitor must be installed, or their cases are skipped. Some cases need data the device has: a game history (`gameSwitcher/browse`, `infoPanel/romscreen`), play activity (`playActivityUI/own-activity`), a battery log (`batteryMonitorUI`, `batmon`), Wi-Fi on (`tweaks/network-services`). Without it the case is skipped and says why.
- **Duration.** The scripts add up to about 17 minutes of key presses and pauses over 65 cases, with 49 launches and 319 frames; with recording the inputs and copying them over Wi-Fi, expect 30 to 45 minutes. It has not been timed on the device yet: ticket #50 does.

If anything goes wrong mid-run, run the command again: the harness first unmounts whatever an interrupted run left mounted and lets runtime.sh go on to MainUI. If the device is stuck, `ssh root@<address> 'sync; reboot'`. Never `kill -9` MainUI or `audioserver`: the device then needs a reboot.

## Where the captures go

A program keeps its capture scripts and their captures in one folder. Until its Port exists that folder is `device-captures/<program>/`: `ports/<program>/` cannot hold it yet, because every folder there is a crate of the workspace. The ticket of the Port moves it whole with `git mv device-captures/<program> ports/<program>/parity/device`; `capture.sh` finds it in either place.

| Path | What |
| --- | --- |
| `cases/<case>.sh` | the capture script, written from the C |
| `data/` | its test data |
| `reference/<case>/<frame>.png` | each frame, the visible framebuffer, upright |
| `reference/<case>/run.txt` | every step with its time; each frame with its geometry, the battery and the time of day |
| `reference/<case>/input/state.txt` | Onion's version, the model, the battery, the time, the MD5 of the binary that ran |
| `reference/<case>/input/manifest.txt` | `<md5> <size> <path>` of every file the program read: settings, theme, language, fonts, data files; `listed <size> <path>` for what is only listed; `absent - <path>` |
| `reference/<case>/stdout`, `stderr`, `status`, `files/` | for a program run directly, as `jpg2png`, and for what a script keeps |
| `inputs/<md5>` | the content of every file the manifests name, once |

The raw dumps stay in `target/device-captures/`, with the runs that failed.

## The tools

- `tools/device/harness.sh` runs on the device, under its busybox `sh`. It launches a program the way MainUI launches an app: the command goes to `/tmp/cmd_to_run.sh` and MainUI is ended with SIGTERM, so runtime.sh runs it with its own environment and starts MainUI again after it. Keys are injected by writing each `input_event` and its `SYN_REPORT` straight to `/dev/input/event0`, with a pause of 0.7 s after each press so the C loses none. Programs end with their own exit key or SIGTERM, never SIGKILL; one that will not end is reported and left running. Every path a program may write is under a copy bind-mounted over it (`protect`, `use`), so the device's own data is never written. The input state is recorded at the first step that lets the program act, before any key reaches a program already running. Its header lists the steps a capture script is made of.
- `tools/device/capture.sh` is the command above.
- `frames` (`tools/frames`, a crate of the workspace for the development machine) turns a dump into a PNG and compares two frames: `frames compare [--tolerance 1] [--mask x,y,w,h]... [--masks <file>] [--diff out.png] a.png b.png` counts the pixels where a channel differs by more than the tolerance (1/255 by default), outside the masked rectangles (the text regions), and exits 1 when any does.

This builds on the conventions of `ports/pippi/parity/on-device.sh`: the device is named by `PARITY_DEVICE` as ssh names it, and reached as `root`. `on-device.sh` stays what it is, a runner of `tools/parity.sh` for command-line cases; the harness is for what needs the screen, the keys or the device's own files.

## What is not scripted, and why

| Program | Not scripted | Why |
| --- | --- | --- |
| `chargingState` | suspending with POWER; the shutdown | keymon acts on POWER too and would put the device to sleep; unplugging or waiting 15 s shuts the device down |
| `easter` | the ending screen | it comes when the logo hits a corner, at a time set by the drawing speed |
| `themeSwitcher` | installing a theme; any run on a card with a theme archive (`.zip`, `.7z`, `.rar`) in `Themes` | installing writes the theme into the device's settings and icons; on every start the C deletes an archive already installed and unpacks the others into `Themes/.previews`, and a copy of `Themes` would not fit in `/tmp`: the scripts are skipped there |
| `packageManager` | applying changes | it installs and removes packages on the SD card |
| `clock` | START | it sets the device's clock |
| `gameSwitcher` | A and MENU (both resume), `--overlay`, saving and loading states; any run while `.tmp_update/.runGameSwitcher` exists | they start a game, or need RetroArch running one; B removes that flag |
| `tweaks` | every item that runs a tool, a reset, a script or a change of setting | a tool or a reset writes to the SD card; a change could only be checked in the copy |
| `installUI` | a real install | the manual session of `installUI` does it on stock firmware |
| `keymon` | POWER alone, held, and with MENU; the Konami code; in-game actions | sleep, shutdown, a screenshot whose mistimed combination is POWER alone; the code's last key also starts MainUI's selection; a game must run |
| `batmon` | low battery, plugging the charger, shutdown | they cannot be provoked; only the warning is, by raising the threshold in a copy of the settings |
| `bootScreen`, `infoPanel`, `prompt`, `playActivityUI`, `batteryMonitorUI` | nothing | |

Frames of animations (`chargingState`, `easter`, the loading screens of `themeSwitcher` and `packageManager`, the slides of `installUI`, which turn every 10 s) depend on timing: compare a Port's frame with the frame it shows, not with the one a grab happened to catch. Text depends on the time of day in `clock`, Tweaks' date and time, and the battery percentage in every header: `run.txt` records both with each frame.

## What only the device shows

The harness is tested on the development machine against a fake device (`.github/scripts/tests/device-harness.test.sh`, also under busybox `sh`), and the command against a local stand-in for ssh (`device-capture.test.sh`). These remain unverified until ticket #50 runs them on the Miyoo Mini Plus:

- that the kernel takes an injected event of 16 bytes followed by its `SYN_REPORT` in one write, and the C reacts to it;
- that `fbset` and `/sys/class/graphics/fb0/{stride,pan,bits_per_pixel}` give the visible buffer, and the dump is BGRA stored upside down as the prototype found;
- that runtime.sh runs `/tmp/cmd_to_run.sh` after MainUI ends on SIGTERM and holds there until the harness lets it go;
- that a bind mount of a copy in `/tmp` over a file or folder of the SD card works for every path the scripts protect, and unmounts once the program ends;
- that the positions the Tweaks scripts count from the C match the menus on the device. The scripts press A only at positions the C fixes on the Miyoo Mini Plus (they are skipped on another model), and before any wrap-around, but a menu that differs from the C would put A on another item;
- the duration above.
