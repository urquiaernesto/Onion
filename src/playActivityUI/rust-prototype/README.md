# PROTOTYPE: playActivityUI as a Rust Port

Throwaway code for the wayfinder ticket [Device prototype of one Port](https://github.com/urquiaernesto/Onion/issues/13). It lives on the `prototype/device-port` branch and is never merged.

It is a rough Port of `src/playActivityUI/playActivityUI.c`: no SDL, drawing straight to `/dev/fb0`, keys from `/dev/input/event0`, text with `ab_glyph`, PNG with `png`, sqlite with `rusqlite` (bundled).

## Run it

- **Build for the device**: `./build.sh`. Needs Docker. The first run builds the derived image (Upstream's toolchain image pinned by digest, plus Rust 1.100.1).
- **Render a frame on a desk**: from `src/playActivityUI`, `PROTO_ROOT=<fake root> cargo run --manifest-path rust-prototype/Cargo.toml -- --dump out.png [page]`. The fake root needs `customer/app/` (fonts) and `mnt/SDCARD/` (database, thumbnails).
- **On the Miyoo Mini Plus**: copy `device/App/PlayActivityRust/` plus the built binary to `/mnt/SDCARD/App/PlayActivityRust/`. It shows up in Apps as "Activity Tracker (Rust)", next to the C original. Its log is `proto.log` in that folder.
- **Sound probes**: `device/App/PlayActivityRust/probe-ao.sh` (direct `libmi_ao.so`, needs the audio device free) and `probe-dsp.sh` (`/dev/dsp` through `libpadsp.so`). Launch them the way MainUI launches an app: write the command to `/tmp/cmd_to_run.sh` and end MainUI.
- **Compare frames**: `tools/capture-on-device.sh <App folder> <name>` on the device launches a program, walks its pages and saves `/dev/fb0`; `tools/fb2png.py rust.raw rust.png c.raw` turns the dumps into PNGs and counts differing pixels. The frames taken on 2026-11-29 are in `captures/` (C on top, Rust below in the zooms).

## Where things are

| File | Replaces |
| --- | --- |
| `src/main.rs` | `playActivityUI.c`, in the same order |
| `src/fb.rs` | SDL video (`display.h`, `sdl_direct_fb.h`) |
| `src/input.rs` | SDL events and key repeat |
| `src/canvas.rs` | SDL surfaces, blit, `SDL_SoftStretch`, SDL_image |
| `src/text.rs` | SDL_ttf and FreeType |
| `src/db.rs` | `play_activity_find_all` |
| `src/names.rs` | `str.c` and `file.c` helpers |
| `src/ao_probe.rs` | nothing: the sound probe |

## Re-test on the device

`IP` is the Miyoo Mini Plus (SSH on, authentication off: `root`, empty password). Run everything from this folder on the Mac. If anything gets stuck, `ssh root@IP 'sync; reboot'` puts the device back; nothing here writes to the SD card except the app folder.

Never `kill -9` MainUI and never kill `audioserver` from a shell: MainUI then hangs and the device needs a reboot.

### Text next to FreeType

The device's own play activity may be empty, so mount the 13-game test database over it (it lives in RAM and goes away on reboot):

```sh
sqlite3 /tmp/proto-test.sqlite < tools/test-db.sql
ssh root@IP 'mkdir -p /tmp/proto-db && cat > /tmp/proto-db/play_activity_db.sqlite' < /tmp/proto-test.sqlite
ssh root@IP 'mount -o bind /tmp/proto-db /mnt/SDCARD/Saves/CurrentProfile/play_activity'
```

Open Apps → "Activity Tracker" and Apps → "Activity Tracker (Rust)" and compare. Press Y for raw names and go to page 2 for the accented and CJK names. When done:

```sh
ssh root@IP 'umount /mnt/SDCARD/Saves/CurrentProfile/play_activity'
```

### The click through `libmi_ao.so`

Volume up, no headphones. This starts the probe the way MainUI starts an app, without `libpadsp.so`; MainUI comes back by itself after about five seconds.

```sh
ssh root@IP 'cat > /mnt/SDCARD/App/PlayActivityRust/probe-ao.sh && chmod +x /mnt/SDCARD/App/PlayActivityRust/probe-ao.sh' < device/App/PlayActivityRust/probe-ao.sh
ssh root@IP 'echo "cd /mnt/SDCARD/App/PlayActivityRust; ./probe-ao.sh" > /tmp/cmd_to_run.sh; killall MainUI'
ssh root@IP 'cat /tmp/ao-direct.log'    # every MI_AO call should end in 0x0
```

### Drawing during install on stock firmware

Not reachable from this prototype. The only program that draws in that context is `installUI`, so the test is a Port of `installUI` run through a real Onion install, on a spare SD card and never on the card in daily use.
