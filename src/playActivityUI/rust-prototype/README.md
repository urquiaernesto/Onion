# PROTOTYPE: playActivityUI as a Rust Port

Throwaway code for the wayfinder ticket [Device prototype of one Port](https://github.com/urquiaernesto/Onion/issues/13). It lives on the `prototype/device-port` branch and is never merged.

It is a rough Port of `src/playActivityUI/playActivityUI.c`: no SDL, drawing straight to `/dev/fb0`, keys from `/dev/input/event0`, text with `fontdue`, PNG with `png`, sqlite with `rusqlite` (bundled).

## Run it

- **Build for the device**: `./build.sh`. Needs Docker. The first run builds the derived image (Upstream's toolchain image pinned by digest, plus Rust 1.100.1).
- **Render a frame on a desk**: from `src/playActivityUI`, `PROTO_ROOT=<fake root> cargo run --manifest-path rust-prototype/Cargo.toml -- --dump out.png [page]`. The fake root needs `customer/app/` (fonts) and `mnt/SDCARD/` (database, thumbnails).
- **On the Miyoo Mini Plus**: copy `device/App/PlayActivityRust/` plus the built binary to `/mnt/SDCARD/App/PlayActivityRust/`. It shows up in Apps as "Activity Tracker (Rust)", next to the C original. Its log is `proto.log` in that folder.
- **Sound probe**: `./playActivityUI --sound-probe /mnt/SDCARD/miyoo/app/sound/change.wav` on the device.
- **Compare frames**: `cat /dev/fb0 > x.raw` on the device while each program is on screen, then `tools/fb2png.py rust.raw rust.png c.raw`.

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
