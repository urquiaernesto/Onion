# `src/common` in Rust

Which Rust module replaces each file of `src/common`. The C of `src/common` stays in the tree until the last program is ported, so an Upstream change to it merges cleanly in a Sync even when Ports already carry that logic. At a Sync, cross the diff of `src/common` with this table: every changed file with a module here is a module to review.

A module keeps the name of the file it replaces and arrives with the first Port that needs it. This table is updated in that same change.

The second column is one of:

- the Rust file that replaces it;
- `not ported yet`: no Port has needed it;
- `none`, with the reason: it will have no counterpart.

| File of `src/common` | Replaced by |
| --- | --- |
| `commands.mk` | none: build rules of the C; the workspace builds through `Cargo.toml` and `ports.mk` |
| `components/JsonGameEntry.h` | not ported yet |
| `components/kbinput_wrapper.h` | none: dead code at the Base; the Port of `tweaks` omits it |
| `components/list.h` | not ported yet |
| `config.mk` | none: build rules of the C; the workspace builds through `Cargo.toml` and `ports.mk` |
| `recipes.mk` | none: build rules of the C; the workspace builds through `Cargo.toml` and `ports.mk` |
| `system/axp.h` | `crates/onion-platform/src/system/axp.rs` |
| `system/battery.h` | not ported yet |
| `system/clock.h` | not ported yet |
| `system/device_model.h` | `crates/onion-system/src/system/device_model.rs` |
| `system/display.h` | not ported yet |
| `system/keymap_hw.h` | not ported yet |
| `system/keymap_sw.h` | not ported yet |
| `system/lang.h` | not ported yet |
| `system/osd.h` | not ported yet |
| `system/rumble.h` | not ported yet |
| `system/screenshot.h` | not ported yet |
| `system/settings.h` | `crates/onion-system/src/system/settings.rs` |
| `system/settings_sync.h` | not ported yet |
| `system/state.h` | `crates/onion-system/src/system/state.rs` |
| `system/system.h` | not ported yet |
| `system/system_utils.h` | not ported yet |
| `system/volume.h` | not ported yet |
| `theme/background.h` | not ported yet |
| `theme/color.h` | not ported yet |
| `theme/config.h` | not ported yet |
| `theme/load.h` | not ported yet |
| `theme/render.h` | not ported yet |
| `theme/render/battery.h` | not ported yet |
| `theme/render/bootScreen.h` | not ported yet |
| `theme/render/dialog.h` | not ported yet |
| `theme/render/footer.h` | not ported yet |
| `theme/render/header.h` | not ported yet |
| `theme/render/list.h` | not ported yet |
| `theme/render/pop_menu.h` | not ported yet |
| `theme/render/textbox.h` | not ported yet |
| `theme/resources.h` | not ported yet |
| `theme/sound.h` | not ported yet |
| `theme/theme.h` | not ported yet |
| `utils/IMG_Save.h` | not ported yet |
| `utils/apply_icons.h` | not ported yet |
| `utils/apps.h` | `crates/onion-system/src/utils/apps.rs` |
| `utils/asan.c` | none: options for the C built with the address sanitizer |
| `utils/config.h` | not ported yet |
| `utils/file.c` | `crates/onion-system/src/utils/file.rs` |
| `utils/file.h` | `crates/onion-system/src/utils/file.rs` |
| `utils/flags.h` | not ported yet |
| `utils/hash.h` | `crates/onion-system/src/utils/hash.rs` |
| `utils/imageCache.c` | not ported yet |
| `utils/imageCache.h` | not ported yet |
| `utils/json.h` | not ported yet |
| `utils/keystate.h` | not ported yet |
| `utils/log.c` | `crates/onion-system/src/utils/log.rs` |
| `utils/log.h` | `crates/onion-system/src/utils/log.rs` |
| `utils/msleep.h` | not ported yet |
| `utils/netinfo.h` | not ported yet |
| `utils/process.h` | not ported yet |
| `utils/retroarch_cmd.c` | not ported yet |
| `utils/retroarch_cmd.h` | not ported yet |
| `utils/rotate180.h` | not ported yet |
| `utils/sdl_direct_fb.h` | not ported yet |
| `utils/sdl_init.h` | none: Ports do not use SDL (ADR 0002) |
| `utils/str.c` | not ported yet |
| `utils/str.h` | not ported yet |
| `utils/surfaceSetAlpha.h` | not ported yet |
| `utils/timer.h` | not ported yet |
| `utils/udp.c` | `crates/onion-system/src/utils/udp.rs` |
| `utils/udp.h` | `crates/onion-system/src/utils/udp.rs` |

## Modules that replace part of their file

A module holds what the Ports so far have called. The rest of its file arrives with the first Port that calls it, and the module's first lines say what it holds. A Sync that changes one of these files is reviewed against the module like any other, and a change to a part not ported yet needs nothing.

- `system/device_model.rs`: `getDeviceModel` and the two models; not `getDeviceSerial`.
- `system/axp.rs` (in `onion-platform`, because it reaches the I2C bus): `axp_read` and `axp_write`.
- `system/settings.rs`: the two settings `state.rs` reads, as they are before `settings_init`.
- `system/state.rs`: `write_mainui_state`.
- `utils/apps.rs`: `getInstalledApps` without labels or the sorted list, and `getAppPosition`.
- `utils/file.rs`: `is_file`, `is_dir`, `file_put_sync`.

## Shared Rust with no file in `src/common`

- `crates/onion-platform/src/lib.rs`: the entry point every Port's `main` calls. The C has nothing like it: a C program already dies from `SIGPIPE` and returns its status from `main`.
- `crates/onion-system/src/test_dir.rs`: a folder of its own for a unit test of the crate. Not part of any program.
- `crates/onion-platform/src/stdio.rs`: stdout and stderr written the way the C library writes them, `popen` with `fgets` and `pclose` for reading a command's output, `sscanf_hex`, the C's `sscanf` with `%x`, and `or_null`, what `printf` prints for a `%s` that is `NULL`. It replaces what the C gets from `<stdio.h>`.
- `crates/onion-platform/src/input.rs`: the events of the input device, read and written 16 bytes at a time. It also names the device, `/dev/input/event0`. It replaces what the C gets from `<linux/input.h>`: `struct input_event` and the `EV_*` numbers, and the question about which keys are held, `EVIOCGKEY`, with `KEY_MAX` for the size of its answer. The names of the buttons are another matter: those are `system/keymap_hw.h`, in the table above.
- `crates/onion-platform/src/stdlib.rs`: `system`, a command run through `sh -c` the way the C library runs it, `atoi`, and `exit`, which writes out stdout first. It replaces what the C gets from `<stdlib.h>`.
- `crates/onion-platform/src/mman.rs`: a file mapped into memory and read and written through volatile accesses, `/dev/mem` on the device, and the `SIGSEGV` a C program dies of when it touches a mapping that failed. It replaces what the C gets from `<sys/mman.h>`.
- `crates/onion-platform/src/i2c.rs`: the I2C bus, opened, given its timeout and retries, and a transfer of messages to a chip through `i2cdev`. It replaces what the C gets from `<linux/i2c-dev.h>` and `<linux/i2c.h>`.
- `crates/onion-platform/src/string.rs`: `strerror`, and `strlen` of bytes that may hold a NUL. It replaces what the C gets from `<string.h>`.
