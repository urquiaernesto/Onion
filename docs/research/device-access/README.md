# Reaching the driver's Miyoo Mini Plus from the development Mac

Scripts from the sessions of 2026-12-01 and 2026-12-02, kept because they worked. They are not the device harness (`tools/device/`); they are what was used to look at the screen and press buttons by hand over ssh.

- SSH is switched on in Tweaks, Network. The login is Onion's default user and password.
- `dev.sh '<command>'` runs one command on the device: at `MIYOO_IP`, else `192.168.86.201` (the house) or `192.168.86.79` (the apartment), whichever answers. It runs nothing unless `/tmp/deviceModel` is `354`. The host key goes to `known_hosts` here, accepted on first use and ignored by the root `.gitignore`. The whole session ends after 40 seconds: the wifi link drops in bursts, and an unbounded session hangs.
- `shot.sh <name>` saves the visible framebuffer as `<name>.png` next to the script. It needs `target/release/frames` (`cargo build --release -p frames`).
- `k.sh` is copied to the device's `/tmp` (see how in the session: base64 through `dev.sh`) and presses buttons: `sh /tmp/k.sh DOWN A` (`HOLD=0.3` holds each press longer).
- `go.sh "<keys>" <seconds> <name>` presses, waits, and takes a screenshot.
- **Launching** a game, making a savestate, and **recovering** a device left without MainUI: `savestate-recipe.md`, with its `runner.sh` and `ss.cfg`.
- A key press that was sent is not sent again when the session then stalls: take a screenshot to see where the device is.

Docker on this Mac (colima) mounts folders under the home directory only, not `/private/tmp`.
The device's own BusyBox runs under `qemu-arm` in the toolchain image only when started through the loader (`ld-linux-armhf.so.3 busybox ...`).
