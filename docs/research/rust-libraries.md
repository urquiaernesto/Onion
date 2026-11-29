# Rust options for the libraries Onion's C programs use

Research for [#6](https://github.com/urquiaernesto/Onion/issues/6), part of the map [#4](https://github.com/urquiaernesto/Onion/issues/4).
Researched on 2026-11-29 against `main` at `22a9c309` (Upstream `07505ea5` plus one docs commit).

Every fact is tagged:

- **[V]** verified: read in this repo's source, Makefiles or shipped binaries, or fetched from the crates.io API or the crate's repository on 2026-11-29.
- **[I]** inferred: a conclusion drawn from verified facts, not observed directly. Nothing here was run on a device.

## Answer in short

No usable, maintained Rust binding for SDL 1.2 exists. The only bindings on crates.io are `sdl` 0.3.6 (last release 2015-06-03, repository `brson/rust-sdl` last pushed the same day) and `sdl1_2-rs` 0.3.7, a single third-party republish of that same abandoned repository from 2023-11-15. Neither covers SDL_ttf. **[V]**

That matters less than it sounds, because of what Onion actually uses SDL for:

- Onion uses SDL 1.2 as an off-screen software blitter, a PNG loader, a text rasteriser and a key-event source. About 25 core SDL functions are called in all of `src/`. **[V]**
- Three programs (`bootScreen`, `gameSwitcher`, `infoPanel`) already skip SDL video and SDL input on the device: they draw into an SDL surface in memory, copy it to a memory-mapped `/dev/fb0`, and read keys from `/dev/input/event0`. **[V]**
- The SDL on the device is not stock SDL. It is Miyoo's build of SDL 1.2.15, linked against seven SigmaStar `libmi_*` libraries and `libshmvar.so`. **[V]**

Recommended route: replace SDL, SDL_image and SDL_rotozoom with Rust code that draws to `/dev/fb0` and reads evdev, use maintained crates for sqlite, JSON and PNG, and keep FFI only for the four things that have no Rust replacement (`libshmvar.so`, the audio output, optionally FreeType, and `libkbinput.so`). Binding the vendor SDL family with a hand-written or bindgen `-sys` crate is the fallback, and it is technically open. The device prototype should decide between the two.

## 1. Per-program dependency table

Sources: each `src/<program>/Makefile`, `src/common/config.mk`, `src/common/recipes.mk`, the `#include` closure of every program computed across `src/` and `include/`, and a grep of every library call. **[V]**

`src/` holds **33 program directories plus `src/common`**, not 34 plus common as the map says. **[V]** Two of the 33 are special: `libgamename` builds a shared library, and `jpg2png` is not built by the top-level `Makefile` (a prebuilt `jpg2png` ships in `static/build/.tmp_update/bin/`). **[V]**

Legend: `●` = on the program's link line (or, for cJSON, compiled in through `INCLUDE_CJSON=1`). `○` = on the link line but no header of that library is included, so the flag is dead. LoC = lines of C/C++ in the program's own directory, excluding `src/common` (8,450 lines, mostly function bodies in headers).

### Programs that draw to the screen

| Program | LoC | Screen | Input | SDL | SDL_image | SDL_ttf | SDL_mixer | rotozoom | cJSON | sqlite3 | libpng | `mi_*` | Other |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| `batteryMonitorUI` | 589 | SDL video | SDL events | ● | ● | ● | | | | ● | | | |
| `bootScreen` | 87 | fb0 direct | none | ● | ● | ● | | ● | ● | | | | `libshmvar` |
| `chargingState` | 269 | SDL video | evdev | ● | ● | ● | | | ● | | | | |
| `clock` | 1,981 | SDL video + `MI_GFX` + fb0 ioctls | SDL events | ● | | | | | | | | `mi_sys`, `mi_gfx` | pthread, own bitmap font |
| `easter` | 286 | SDL video | SDL events | ● | ● | ● | ● | | | | | | |
| `gameSwitcher` | 2,103 | fb0 direct | evdev (+ grab) | ● | ● | ● | | ● | ● | ● | ● | | pthread, UDP |
| `infoPanel` | 835 | fb0 direct | evdev | ● | ● | ● | | ● | ● | | | | |
| `installUI` | 267 | SDL video | SDL events | ● | ● | ● | | | ● | | | | pthread |
| `keymon` | 1,515 | fb0 direct (OSD overlay) | evdev (+ grab) | ● | | ● | | | ● | | ● | | `libshmvar`, pthread, UDP |
| `packageManager` | 1,421 | SDL video | SDL events | ● | ● | ● | | | ● | | | | |
| `playActivityUI` | 282 | SDL video | SDL events | ● | ● | ● | | | | ● | | | |
| `prompt` | 360 | SDL video | SDL events + evdev | ● | ● | ● | ● | ● | ● | | | | `libshmvar`, pthread |
| `themeSwitcher` | 695 | SDL video | SDL events | ● | ● | ● | | | ● | | | | |
| `tweaks` | 4,361 | SDL video | SDL events | ● | ● | ● | ● | ● | ● | | | | `libkbinput`, `libshmvar`, pthread, sockets |

"SDL video" means `SDL_Init(SDL_INIT_VIDEO)` + `SDL_SetVideoMode(640, 480, 32, SDL_HWSURFACE)` + `SDL_Flip`, which goes through the vendor SDL's patched fbcon driver. "fb0 direct" means `src/common/utils/sdl_direct_fb.h` and `src/common/system/display.h`: SDL is never initialised, the program blits into `SDL_CreateRGBSurface` memory and copies it to every buffer of the mapped framebuffer. **[V]**

### Programs that produce images without a screen

| Program | LoC | What it does | SDL | SDL_image | SDL_ttf | rotozoom | cJSON | libpng | `mi_*` | Other |
|---|---|---|---|---|---|---|---|---|---|---|
| `mainUiBatPerc` | 84 | Renders the battery percentage into a PNG that MainUI shows | ● | ● | ● | ● | ● | ● | | `libshmvar` |
| `pngScale` | 233 | Scales a PNG with the SoC's 2D blitter | ○ | | | | | ● | `mi_sys`, `mi_gfx` | `libshmvar` ○ |
| `jpg2png` | 196 | Decodes a JPEG, scales it with the 2D blitter, writes a PNG | | | | | | ● | `mi_sys`, `mi_gfx` | static `libjpeg` |

### Programs with no graphics

| Program | LoC | cJSON | sqlite3 | Other libraries | Direct Linux interfaces |
|---|---|---|---|---|---|
| `axp` | 56 | | | | `/dev/i2c-1` (`I2C_RDWR`) |
| `batmon` | 656 | | ● | `libshmvar`, pthread | `/dev/sar` ioctls (battery ADC), sysfs GPIO, `/dev/fb0` |
| `cpuclock` | 145 | | | | `mmap` of `/dev/mem` (PLL registers), sysfs cpufreq |
| `detectKey` | 31 | | | | `/dev/input/event0` (`EVIOCGKEY`) |
| `gameNameList` | 476 | | ● | `libdl` (`dlopen` of `libgamename.so`) | |
| `libgamename` | 51 | | | C++ standard library only | (shared library, see section 4) |
| `pippi` | 45 | | | | |
| `playActivity` | 1,176 | | ● | | |
| `pressMenu2Kill` | 35 | | | | `/dev/input/event0` read, `kill` |
| `randomGamePicker` | 440 | ● | ● | | |
| `read_uuid` | 68 | | | `mi_sys` ○ | `popen` of `/config/riu_r` |
| `renameRom` | 148 | ● | ● | | |
| `sendkeys` | 39 | | | | writes `input_event` to `/dev/input/event0` |
| `sendUDP` | 63 | | | | UDP socket |
| `setState` | 24 | ● | | | |
| `tree` | 248 | | | | |

Ten programs need no external library at all: `axp`, `cpuclock`, `detectKey`, `pippi`, `pressMenu2Kill`, `read_uuid`, `sendkeys`, `sendUDP`, `tree`, and `setState` (cJSON only). **[V]**

### Linux interfaces used directly

All of these are reached from `src/common/system/` unless a program is named. **[V]**

| Interface | Where | Used for |
|---|---|---|
| `/dev/fb0`: `mmap`, `FBIOGET_VSCREENINFO`, `FBIOPUT_VSCREENINFO`, `FBIOGET_FSCREENINFO`, `FBIOPAN_DISPLAY` | `display.h`, `osd.h`, `screenshot.h`, `clock/gfx.c` | Drawing, OSD bars, screenshots, resolution |
| `/dev/input/event0`: `read`, `poll`, `EVIOCGRAB`, `EVIOCGKEY`, `write` | `sdl_direct_fb.h`, `keymon`, `chargingState`, `prompt`, `detectKey`, `pressMenu2Kill`, `sendkeys` | Buttons |
| `/dev/i2c-1`: `I2C_RDWR`, `I2C_TIMEOUT`, `I2C_RETRIES` | `axp.h` | AXP power-management chip at I2C address `0x34` |
| `/dev/rtc0`: `RTC_RD_TIME`, `RTC_SET_TIME` | `clock.h` | Clock |
| `/dev/sar`: two custom ioctls | `batmon` | Battery ADC |
| `/dev/mi_ao`: three ioctls by raw number | `volume.h` | Volume and mute |
| `/dev/mem`: `mmap` at `0x1F206000` | `cpuclock` | CPU PLL registers |
| sysfs GPIO, PWM, cpufreq | `system.h`, `battery.h`, `display.h`, `rumble.h`, `tweaks` | Charging detect, backlight, rumble, governor |
| SysV shared memory, key `KMON` | `libshmvar.so` through `settings_sync.h` | Settings shared with MainUI and the vendor SDL |
| `/proc/<pid>/...`, `/proc/mi_modules/...` | `process.h`, `keymon`, `clock/gfx.c` | Process lookup |
| UDP sockets, `SIOCGIFADDR` | `udp.c`, `netinfo.h` | RetroArch network commands, IP address |
| `system`, `popen`, `fork`/`exec`, `signal`, `flock`, `reboot` | many | Shelling out to scripts |

`<regex.h>` is included by `src/common/utils/file.c` but `regcomp` and `regexec` are never called. **[V]**

## 2. What is on the device

| Library | Where it comes from | Version | Notes |
|---|---|---|---|
| `libSDL-1.2.so.0` | `static/build/miyoo/lib/` | 1.2.15 (file `0.11.4`) | Miyoo build. `NEEDED`: `libmi_common`, `libmi_sys`, `libmi_disp`, `libmi_panel`, `libmi_gfx`, `libmi_divp`, `libmi_ao`, `libshmvar`. Contains `src/video/fbcon/sstardisp.c` and `verify_gfx.c`, which are not in stock SDL. **[V]** |
| `libSDL_image-1.2.so.0` | same | 1.2.12 | Built against libpng 1.2.56. Does not link libjpeg and contains the stub error "JPEG images are not supported". **[V]** |
| `libSDL_ttf-2.0.so.0` | same | 2.0.11 | Built against FreeType 2.10.1 (`libfreetype.so.6.17.1`, also shipped). **[V]** |
| `libSDL_mixer-1.2.so.0` | same | 1.2.12 | `NEEDED` `libmad`. No Ogg, FLAC or MOD support. **[V]** |
| `libSDL_rotozoom.so` | `lib/`, built from `include/SDL/SDL_rotozoom.c` | n/a | Source is in the repo. Depends only on libc. **[V]** |
| cJSON | `include/cjson/cJSON.c`, compiled into each program | 1.7.15 | Source is in the repo. **[V]** |
| `libsqlite3.so.0` | `lib/` | 3.39.0 (2022-06-25) | Amalgamation source is in `include/sqlite3/`. **[V]** |
| `libpng12.so.0` | `lib/libpng.so`, `static/build/miyoo/lib/` | 1.2.56 (header in `include/png/` says 1.2.59) | **[V]** |
| `libshmvar.so` | `lib/` and `static/build/miyoo/lib/` (identical files) | n/a | Closed, stripped. Wraps `shmget`/`shmat`/`shmdt`. Four exported functions. **[V]** |
| `libkbinput.so` | `lib/` | n/a | Closed, stripped C++. Calls `SDL_Init`, `SDL_SetVideoMode`, `SDL_Flip`, `TTF_OpenFont` itself. **[V]** |
| `libgfx.so` | `lib/`, built from `include/gfx/gfx.c` | n/a | No program in `src/` links it. **[V]** |
| `libmi_*.so` | Stock firmware, `/config/lib` (on `LD_LIBRARY_PATH` in `runtime.sh`) | n/a | Not in this repo. Neither are their headers. **[V]** |
| SDL and `mi_*` headers | The toolchain image's sysroot | n/a | The repo has no `SDL.h` and no `mi_*.h`. **[V]** That they live in the image is **[I]**; ticket #5 covers the image. |

## 3. SDL 1.2: the binding question

### What exists

| Crate | Latest | Released | State |
|---|---|---|---|
| `sdl` | 0.3.6 | 2015-06-03 | Repository `brson/rust-sdl`: last push 2015-06-03, depends on `libc = "0.1"`, `num = "0.1.24"`, `rand = "0.3"`. Written for Rust 1.0-era compilers. Covers SDL, SDL_image, SDL_mixer. No SDL_ttf. **[V]** |
| `sdl1_2-rs` | 0.3.7 | 2023-11-15 | One release, by a different publisher, pointing at the same `brson/rust-sdl` repository. 66 recent downloads. **[V]** |
| `sdl_image` | 0.3.8 | 2023-11-15 | Same publisher and repository as `sdl1_2-rs`. **[V]** |
| `sdl2` | 0.39.0 | 2026-11-18 | Maintained, but binds SDL 2, a different API. **[V]** |
| `sdl3` | 0.23.0 | 2026-11-28 | Maintained, but binds SDL 3, a different API. **[V]** |

Searches on crates.io for `sdl 1.2`, `sdl1.2`, `sdl12`, `sdl-1.2`, `sdl_ttf` and `sdl_mixer` returned nothing else for SDL 1.2. **[V]**

Upstream SDL 1.2 itself is deprecated: the `libsdl-org/SDL-1.2` repository description reads "DEPRECATED, please use https://github.com/libsdl-org/SDL for new projects". **[V]**

### The two real routes

**Route A: replace SDL with Rust code (recommended).**

Draw into a plain 32-bit pixel buffer owned by Rust, present it by copying to the mapped `/dev/fb0`, read buttons from `/dev/input/event0`. This is a port of what `sdl_direct_fb.h` and `display.h` already do in C for three programs.

- For: no dependency on a closed vendor fork of a deprecated library. The drawing code becomes safe Rust that can be unit-tested and run on a development machine. `unsafe` shrinks to one `mmap` and a handful of ioctls.
- For: the SDL surface that Onion needs is small. The calls are `SDL_BlitSurface` (197 call sites), `SDL_FreeSurface`, `SDL_CreateRGBSurface`, `SDL_FillRect`, `SDL_Flip`, `SDL_SetAlpha`, `SDL_MapRGB(A)`, `SDL_ConvertSurface`, `SDL_SoftStretch`, `SDL_GetTicks`, `SDL_PollEvent`, plus init and teardown. **[V]**
- Against: the ten programs that use "SDL video" today would switch to the direct framebuffer path. The C code already uses that path on the device for `bootScreen` (at boot), `gameSwitcher` (over RetroArch), `infoPanel` and the `keymon` overlay. **[V]** That it behaves the same in every context the other ten run in (launched from MainUI, during install on stock firmware) is **[I]** and is the first thing the device prototype should check.
- Against: the vendor SDL driver calls `MI_DISP_*`, `MI_GFX_*` and `MI_AO_*`. **[V]** Anything it does at `SDL_SetVideoMode` time that the direct path does not (panel or layer setup, rotation, flip synchronisation) has to be found by testing. The direct path already handles the 180° panel rotation and writes every buffer of the virtual framebuffer. **[V]**
- Against: alpha blending must match SDL's per-pixel-alpha and per-surface-alpha rules (`SDL_SetAlpha`, `SDL_SRCALPHA`), or themes will look different.

**Route B: FFI to the vendor SDL family already on the device (fallback).**

Write a small `-sys` crate (bindgen, or about 50 hand-written `extern "C"` declarations) for `libSDL`, `libSDL_image`, `libSDL_ttf`, `libSDL_mixer`, with one safe wrapper crate on top.

- For: identical pixels, identical video and audio paths, `libkbinput.so` keeps working inside `tweaks`. Lowest Parity risk.
- Against: every UI Port keeps the vendor SDL (1.6 MB for `libSDL` alone, SDL 1.2.15 dates from 2012) in its address space, reached through `unsafe`. The memory-safety gain is limited to Onion's own logic.
- Against: cross-linking needs the vendor `.so` files and their `libmi_*` dependencies visible to the linker, plus SDL 1.2 headers for bindgen and `libclang` in the build image. **[I]**
- Against: no host build. The Ports could only be run on the device.

The existing `sdl` crate is not a third route. It would need a rewrite to compile on a current toolchain and has no SDL_ttf. **[I]**

## 4. Recommendation per library

| Library | Route | Crate or approach | Latest release | Kind |
|---|---|---|---|---|
| SDL 1.2 (video, surfaces, events, timer) | Replace | Own pixel buffer and blitter; framebuffer through `rustix` or `nix` ioctls plus `memmap2` | `rustix` 1.1.6 (2026-10-27), `memmap2` 0.9.12 (2026-10-21) | Pure Rust, small `unsafe` |
| SDL input | Replace | `evdev` | 0.13.2 (2025-09-15) | Pure Rust |
| SDL_image | Replace | `png` (or `image` with only the `png` feature) | `png` 0.18.1 (2026-02-14) | Pure Rust |
| SDL_ttf + FreeType | Replace, with a Parity caveat | `fontdue`, or `skrifa` + a rasteriser. Fallback: `freetype-rs` against the device's `libfreetype.so.6` | `fontdue` 0.9.5 (2026-10-19), `skrifa` 0.50.0 (2026-11-10), `freetype-rs` 0.38.0 (2025-01-08) | Pure Rust, or FFI |
| SDL_mixer | FFI, pending the prototype | `hound` to decode the WAV; output through `libmi_ao.so` or keep SDL_mixer | `hound` 3.5.1 (2023-09-25) | FFI for output |
| SDL_rotozoom | Replace | Port `zoomSurface` and the 180° rotation from `include/SDL/SDL_rotozoom.c` | n/a | Pure Rust |
| cJSON | Replace | `serde_json` with `preserve_order` | 1.0.154 (2026-10-11) | Pure Rust |
| sqlite3 | Maintained crate | `rusqlite` with the `bundled` feature | 0.43.0 (2026-11-15) | FFI inside the crate, C compiled in |
| libpng | Replace | `png` | 0.18.1 (2026-02-14) | Pure Rust |
| libjpeg (`jpg2png`) | Replace | `zune-jpeg` or `jpeg-decoder` | `zune-jpeg` 0.5.15 (2026-03-26), `jpeg-decoder` 0.3.2 (2025-06-21) | Pure Rust |
| `mi_sys`, `mi_gfx` | Replace | Software scaling: `fast_image_resize`, or a ported bilinear scaler | `fast_image_resize` 6.2.0 (2026-11-20) | Pure Rust |
| `libshmvar.so` | FFI | Four hand-written `extern "C"` declarations | n/a | FFI to a closed library |
| `libkbinput.so` | Decide in architecture | FFI is only possible under Route B | n/a | Closed library |
| `libdl` (`gameNameList`) | Maintained crate | `libloading`, or call the Rust function directly | 0.9.1 (2026-11-13) | FFI |
| pthread | Standard library | `std::thread`, `std::sync` | n/a | Pure Rust |
| Sockets | Standard library | `std::net::UdpSocket` | n/a | Pure Rust |
| I2C | Maintained crate or raw ioctl | `i2cdev` | 0.6.2 (2025-11-11) | Pure Rust |
| RTC, SAR ADC, `mi_ao` volume ioctls | Raw ioctls | `rustix` or `nix` ioctl helpers | `nix` 0.32.0 (2026-11-14) | `unsafe` |
| `/dev/mem` | Raw `mmap` | `memmap2` plus volatile reads | 0.9.12 | `unsafe` |
| sysfs GPIO, PWM, cpufreq | Standard library | `std::fs` reads and writes | n/a | Pure Rust |
| `system`, `popen`, `fork`/`exec` | Standard library | `std::process::Command` | n/a | Pure Rust |
| Signals | Maintained crate | `signal-hook` | 0.4.6 (2026-10-31) | Pure Rust API |

All release dates are from the crates.io API. **[V]** Whether a crate fits is **[I]** until a Port uses it.

### Notes per library

**SDL_image.** Only `IMG_Load` on PNG files, `IMG_Init(IMG_INIT_PNG)` and `IMG_Quit` are used. **[V]** The device's SDL_image was built without JPEG support. **[I]** `IMG_Save` in `src/common/utils/IMG_Save.h` is Onion's own function on top of libpng. **[V]**

**SDL_ttf.** The whole use is `TTF_OpenFont`, `TTF_RenderUTF8_Blended` (41 call sites), `TTF_SizeUTF8`, `TTF_FontLineSkip`, `TTF_FontHeight`, `TTF_SetFontStyle`, `TTF_FontFaceFamilyName` and init, close and error calls. **[V]** No pure-Rust rasteriser reproduces FreeType 2.10.1's hinted output pixel for pixel, so glyph shapes and text widths will differ slightly. **[I]** If Parity is defined as pixel-identical screenshots, text is where it breaks, and the fallback is `freetype-rs` (maintained by PistonDevelopers, last release 2025-01-08) against the `libfreetype.so.6` on the device, with SDL_ttf's layout rules ported by hand. If Parity means "looks the same to the user", `fontdue` is the simplest choice.

**SDL_mixer.** Only three programs enable audio (`easter`, `prompt`, `tweaks`, through `-DHAS_AUDIO`). They call `Mix_OpenAudio(48000, 32784, 2, 4096)`, `Mix_LoadWAV`, `Mix_PlayChannel`, `Mix_Volume`, `Mix_CloseAudio`. `Mix_LoadMUS` appears only inside `resource_getBGM`, which no program calls. **[V]** So the entire audio need is playing one short WAV (`change.wav`) when the selection changes. Sound on this device goes out through the SigmaStar `MI_AO` API: the vendor SDL links `libmi_ao.so` and calls `MI_AO_Enable`, `MI_AO_EnableChn`, `MI_AO_SetPubAttr`. **[V]** The maintained Rust audio stack (`cpal` 0.18.2, `rodio` 0.23.0) targets ALSA on Linux, and nothing in Onion's own code uses ALSA, so it is unlikely to work unchanged. **[I]** Options, in order of preference: bind the few `MI_AO_*` calls directly; keep SDL and SDL_mixer for audio only in those three programs; drop the click sound and accept the Parity loss. The prototype should try the first.

**cJSON.** Parity gotchas, all read in `include/cjson/cJSON.c` or the callers: **[V]**

- `cJSON_GetObjectItem` matches keys case-insensitively and is the function used at 23 call sites. `serde_json` is case-sensitive.
- `cJSON_Print` indents with tabs and writes `"key":<tab>value`. Files rewritten this way are theme `config.json`, package `config.json`, language files and MainUI's `system.json`. `serde_json` needs a custom `Formatter` to produce the same bytes. Any valid JSON should still load, since MainUI and cJSON parse rather than compare bytes. **[I]**
- cJSON keeps object keys in file order. `serde_json` needs the `preserve_order` feature, or rewriting a file will reorder it.
- Numbers print with `%1.15g`, falling back to `%1.17g`.
- cJSON keeps duplicate keys and returns the first. `serde_json` keeps the last.
- Not all "JSON" goes through cJSON. `settings.h` writes its file with `fprintf`, `batmon` writes a JSON line with `fprintf`, and `file_parseKeyValue` (11 call sites) pulls single values out of JSON-like files with string search. A strict parser would reject files the C code accepts today.

**sqlite3.** `rusqlite` 0.43.0 requires SQLite 3.45.3 or newer when linking to a system library. **[V]** Onion ships 3.39.0. **[V]** So linking Ports against the `libsqlite3.so.0` already on the device is not possible with the current `rusqlite`. The `bundled` feature compiles SQLite 3.54.1 into each binary instead. **[V]** Consequences:

- Eight programs use sqlite (`batmon`, `batteryMonitorUI`, `gameNameList`, `gameSwitcher`, `playActivity`, `playActivityUI`, `randomGamePicker`, `renameRom`). Each would carry its own copy of SQLite, on the order of a megabyte each. **[I]** One multi-call binary, or replacing the shipped `libsqlite3.so.0` with a newer one and linking dynamically, avoids that.
- `bundled` needs a C cross-compiler at build time (`arm-linux-gnueabihf-gcc` from the toolchain). **[I]**
- The databases are `play_activity_db.sqlite`, `battery_logs.sqlite` and the per-system `<name>_cache6.db` / `_cache2.db` that MainUI also reads and writes. **[V]** A newer SQLite writes files an older one can read as long as no newer schema feature is used; Ports that keep the existing SQL unchanged stay compatible. **[I]**
- The C code builds SQL with `sqlite3_mprintf` (24 call sites). **[V]** Ports should bind parameters instead; results are the same for valid input. **[I]**

**libpng.** Used directly only to write PNGs (`IMG_Save.h`, `screenshot.h`, `pngScale`, `jpg2png`) and, in `pngScale`, to read one. **[V]** The `png` crate writes valid PNGs with different compressed bytes; any byte-for-byte comparison of generated PNGs will fail while the images are identical. **[I]**

**`mi_sys` and `mi_gfx`.** Used by exactly three programs. `pngScale` and `jpg2png` use `MI_SYS_Mmap` and `MI_GFX_BitBlit` as a hardware image scaler. `clock` uses them in `gfx.c` for hardware blits and flips. `read_uuid` links `mi_sys` without using it. **[V]** The scraper script already works around `jpg2png` crashing on large images "due to GFX memory limit" by falling back to a software tool. **[V]** Software scaling in Rust removes the vendor dependency and that crash; scaled pixels will differ slightly from the hardware filter. **[I]** `clock` is derived from third-party code (MIT, Gameblabla) and could move to the common framebuffer path. **[I]** If the hardware path must be kept, the route is bindgen against `mi_sys.h` and `mi_gfx.h` from the toolchain image.

**`libshmvar.so`.** Closed and stripped, with no source in the repo. It shares settings (volume, brightness, colour, and so on) with MainUI and with the vendor SDL through a SysV segment keyed `KMON`. **[V]** The segment layout is not documented, so reimplementing it with `shmget` in Rust would mean reverse engineering. **[I]** Four `extern "C"` declarations from `include/shmvar/shmvar.h` are enough.

**`libkbinput.so`.** The on-screen keyboard, called once from `tweaks` (`launch_keyboard` in `src/tweaks/actions.h`). It initialises SDL video itself. **[V]** Under Route A, `tweaks` cannot call it in-process without also loading the vendor SDL. A script already runs a standalone `./bin/kbinput -i <text> -t <title>` executable, so spawning that is one way out; where that executable is built was not traced. **[I]**

**`libgamename`.** A C++ shared library that Onion copies to `miyoo/lib/`, overriding the stock one, so MainUI loads it. The stock library exports only the C++-mangled symbol `_Z11GetGameNamePKcS0_`. **[V]** So MainUI calls the mangled name **[I]**, and a Rust `cdylib` Port must export that exact symbol (`#[unsafe(export_name = "_Z11GetGameNamePKcS0_")]`) as well as `GetGameNameForC`, and return a pointer that stays valid after the call. This Port is `unsafe extern "C"` by nature.

## 5. Facts that bear on other decisions

**Architecture.**
- `src/common` is 8,450 lines, almost all function definitions inside headers, with global state (`g_display`, `settings`, `video`, `screen`). Every program compiles its own copy. **[V]** A shared Rust crate is the natural home.
- Two rendering backends already exist in the C code: vendor SDL video and direct framebuffer. **[V]** Route A collapses them into one.
- The theme renderer (`src/common/theme/`, about 2,100 lines) is used by nine programs: `bootScreen`, `gameSwitcher`, `infoPanel`, `keymon`, `mainUiBatPerc`, `prompt`, `tweaks`, plus the theme config in `chargingState` and `themeSwitcher`. **[V]** It is the largest single shared piece and it is where blending and text Parity are decided.

**Device prototype.** It should answer three questions this research could not: whether the direct framebuffer path presents correctly in every launch context without the vendor SDL's video init; whether audio can be played through `libmi_ao.so` from Rust; whether pure-Rust text is acceptable next to the FreeType original.

**Parity verification.**
- Screenshots will not be pixel-identical if text moves to a pure-Rust rasteriser.
- Generated PNG files will not be byte-identical.
- JSON written by Ports is byte-identical only with a cJSON-style formatter.
- Scaled images from `pngScale` and `jpg2png` will differ if the hardware scaler is replaced.
- Comparing sqlite databases must be done on content (`.dump`), not on file bytes.

**Migration order.**
- Ten programs need no library decision at all (listed in section 1) and can be ported first.
- Next come the sqlite and cJSON command-line programs: `playActivity`, `randomGamePicker`, `renameRom`, `gameNameList`, `setState`, `batmon`.
- The UI programs wait on the SDL decision. `tweaks` (4,361 lines, plus `libkbinput`) and `keymon` (1,515 lines, touching nearly every device interface) are the hardest.
- `jpg2png` has no build recipe in the top-level `Makefile` today; a Port would be the first time it is built from source in this repo's normal build.

**`unsafe` and FFI policy.** Under Route A the unavoidable `unsafe` is: the framebuffer `mmap`, the `/dev/mem` `mmap`, the custom ioctls (framebuffer, evdev grab, RTC, SAR ADC, `mi_ao` volume), `libshmvar.so`, the audio output, and the `libgamename` export. Everything else in the table has a safe API. All of it fits in one platform crate. **[I]**

**Toolchain (ticket #5).**
- `rusqlite` 0.43.0 declares a minimum Rust version of 1.89. **[V]**
- `bundled` sqlite needs the C cross-compiler. Route B and any `mi_*` bindgen need `libclang` and the vendor headers and libraries from the image. **[I]**
- The device libraries are glibc builds (`libc.so.6`, `ld-linux-armhf.so.3`). **[V]** Any Port that links `libshmvar.so` must be a glibc `armv7-unknown-linux-gnueabihf` binary, dynamically linked. **[I]**

## 6. Candidates for the first device prototype

The smallest programs that both draw to the screen and read input:

| Program | LoC | Why |
|---|---|---|
| `playActivityUI` | 282 | An app launched from MainUI. PNG, text, scrolling list, SDL key events, read-only sqlite. Barely touches `src/common`. The most representative small UI. |
| `easter` | 286 | Images, text and the audio path, with almost no shared code. The cheapest way to test sound. |
| `chargingState` | 269 | PNG animation, evdev input with `poll`, backlight and rumble. No text. Runs outside MainUI, in the charging boot path. |

`installUI` (267 lines) is smaller but only runs inside the installer on stock firmware, which makes it awkward to iterate on. `bootScreen` (87 lines) is the smallest program on the direct framebuffer path but reads no input. `infoPanel` (835 lines) is the smallest program that uses direct framebuffer and evdev together, and it pulls in the whole theme renderer.

## Sources

- This repository at `22a9c309`: `Makefile`, `src/*/Makefile`, `src/common/*.mk`, `src/`, `include/`, `lib/`, `static/build/miyoo/lib/`, `static/build/.tmp_update/runtime.sh`.
- ELF dynamic sections and embedded strings of the shipped libraries, read with a script and `strings`.
- crates.io API, `https://crates.io/api/v1/crates/<name>`, for every crate named above.
- `https://github.com/brson/rust-sdl` (repository metadata, commit list, `Cargo.toml`, `README.md`).
- `https://github.com/rusqlite/rusqlite` `README.md` (minimum and bundled SQLite versions).
- `https://github.com/libsdl-org/SDL-1.2` (repository description).
