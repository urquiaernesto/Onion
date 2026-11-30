# Ports draw to the framebuffer and read evdev, without Miyoo's SDL

Ten of Onion's C programs reach the screen through Miyoo's closed build of SDL 1.2.15, and no maintained Rust binding for SDL 1.2 exists. Every Port with a screen instead draws to `/dev/fb0` and reads buttons from `/dev/input/event0` in Rust, renders text with `ab_glyph`, and plays its one sound by writing PCM to `audioserver`'s pipe. This keeps closed C out of the Ports' address space and lets a Port build and render on the development machine. A prototype Port of `playActivityUI` was indistinguishable from its C original on a Miyoo Mini Plus.

## Considered Options

- **Bind the vendor SDL family through FFI.** Rejected: it gives identical pixels, but every Port with a screen would keep a closed library from 2012 in its process, reached through `unsafe`, so the memory-safety gain would stop at Onion's own logic. It also rules out building or checking a Port anywhere but on the device.
- **FreeType through FFI for text.** Rejected: Parity already accepts glyph edges that are smoothed differently when content, position and size match, and the prototype measured the same position and size.
- **`fontdue` for text.** Rejected: it parses every glyph when a font is opened, which took 9.8 s and 73 MB for `wqy-microhei.ttc` on the device.
- **Sound through `MI_AO` directly.** Rejected: `audioserver` holds the audio device whenever Onion runs.

## Consequences

- Ports do not take a virtual terminal, which the vendor SDL did. Button presses also reach the kernel console on `tty1`, as they already do for Upstream's direct-framebuffer programs (`bootScreen`, `gameSwitcher`, `infoPanel`). Ports leave the console keyboard alone; this is a known exposure.
- SDL's behaviour that a person can notice has to be reproduced by hand: key repeat (300 ms, then every 50 ms), surface blitting and scaling.
- Text is not pixel-identical to the C program's. Each screen with text is approved by eye once.
- The same route runs during install on stock firmware, with no special case for `prompt` and `installUI`.
- The on-screen keyboard that `tweaks` links from the closed `libkbinput.so` initialises SDL video itself, so it cannot be called from a Port. Nothing calls it at the Base. If Upstream starts using it, the keyboard has to be written in Rust.
- The sound route was confirmed by ear on a Miyoo Mini Plus: a Port opens `/tmp/audio_fifo_server` read-write and writes S16LE 48 kHz stereo PCM, converting the sound to that format itself.
- A Port scales its samples by `bgmvol / 20`, which SDL_mixer did for the C. The hardware volume and mute stay outside the Port.
- The pipe does no mixing: each writer's sound plays after the other's. A click survives next to another writer; a sound of one second came out broken up next to MainUI.
- When `audioserver` has been killed its pipe stays in `/tmp`, so a write is lost in silence and one larger than the pipe (64 KB) blocks forever. A Port never makes a blocking write larger than the pipe holds.
