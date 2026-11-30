# How a program reaches the speaker through audioserver

Research for [#20](https://github.com/urquiaernesto/Onion/issues/20), part of the map [#4](https://github.com/urquiaernesto/Onion/issues/4). Done on 2026-11-29 against `main` at `fef981be`, with the device prototype on `prototype/device-port` at `7353c8fb`.

## Answer

`libpadsp.so` is an `LD_PRELOAD` shim that turns the OSS device `/dev/dsp` into a named pipe. When a program opens `/dev/dsp`, the shim opens `/tmp/audio_fifo_server` instead and returns that fd. `write` on the fd goes straight into the pipe as raw PCM, with no conversion. OSS `ioctl`s go to `audioserver` as fixed 24-byte messages on `/tmp/audio_fifo_ioctl_req`, and the replies come back as 28-byte messages on `/tmp/audio_fifo_ioctl_res`. `audioserver` creates the three fifos. It owns `MI_AO`, set up once at start for 48 kHz stereo, and passes whatever it reads from the server fifo to `MI_AO_SendFrame`.

The crash is a bug in the shim. **The `/dev/dsp` branch of the shim's `open` calls the real libc `open` through a cached function pointer without loading it first.** The pointer is filled lazily by `dlsym(RTLD_NEXT, "open")`, but only on the shim's other branches, such as an `open` of any other path. If the first `open` or `openat` the process sends through the shim is for `/dev/dsp`, the shim jumps to address 0.

A C program linked against the vendor SDL never meets this case. `SDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO)` opens `/dev/fb0` and other device files through `open` before audio opens `/dev/dsp`, and the vendor SDL imports the plain `open` symbol. The Rust binary's file opens all go through `std`, which calls `open64`, a symbol the shim does not hook. So the probe's `libc::open("/dev/dsp")` was the first `open` the shim ever saw.

Nothing else is missing. The shim needs no SDL state and no particular thread, and it has no other initialisation order. Its `write`, `ioctl` and `close` hooks load their own pointers lazily and are safe.

**The likely fix for a Rust Port** is to skip the shim and speak to `audioserver` directly. Open `/tmp/audio_fifo_server` with `O_RDWR`, exactly as the shim does, using plain `std::fs::OpenOptions`. Then write signed 16-bit little-endian stereo PCM at 48 kHz, the format Onion's own C code asks SDL_mixer for. This works whether or not `libpadsp.so` is preloaded and needs no `unsafe`. A smaller fallback keeps the OSS path: call `libc::open` once on any other path (for example `/dev/null`) and close it before opening `/dev/dsp`, which loads the pointer. Neither fix has run on the device yet.

## How the facts were checked

Each fact is marked **Verified** (read from the binary or a primary source in this session) or **Inferred** (reasoned from verified facts, not observed). There was no device access. Everything about the binaries comes from static reading: `objdump -d/-T/-R/-p/-s` (LLVM's, on macOS) and `strings`. The REA decompiler was not available because no provider (Ghidra, IDA, Hopper) is configured here, so the shim was read as ARM disassembly.

- `static/build/miyoo/lib/libpadsp.so`: ELF32 ARM shared object, not stripped, built from one `padsp.c` with Miyoo's `gcc-arm-8.2-2018.08` toolchain (path in its symbol table). Last changed in Onion by `176c80a1`.
- `static/build/miyoo/app/audioserver`: ELF32 ARM executable, stripped. Last changed by `269ebd61` ("Updating audioserver and Miyoo libs").
- `static/build/miyoo/lib/libSDL-1.2.so.0`: the vendor SDL, for its imports and strings.
- The prototype probe `src/playActivityUI/rust-prototype/src/ao_probe.rs` and its results in [#13](https://github.com/urquiaernesto/Onion/issues/13).

Addresses below are virtual addresses in the binary named.

## Where the shim comes from

| Fact | Status | Source |
| --- | --- | --- |
| The shim's local names (`function_enter`, `recursion_key`, `recursion_key_alloc`, `recursion_key_once`, `func_mutex`, `real_open`, `dsp_ioctl`) are the names used in PulseAudio's `src/utils/padsp.c`, an `LD_PRELOAD` OSS wrapper from 2006. Miyoo's file is a rewrite of it that sends audio to pipes instead of PulseAudio. | Verified for the names; the rewrite is inferred | `libpadsp.so` `.symtab`; PulseAudio `padsp.c` ([mirror](https://code.delx.au/pulseaudio/blob/a67c21f093202f142438689d3f7cfbdf4ea82eea:/src/utils/padsp.c)); [2006 commit announcement](https://lists.freedesktop.org/archives/pulseaudio-commits/2006-May/000494.html) |
| In PulseAudio, every use of the real `open` is preceded by `LOAD_OPEN_FUNC()`, which fills the pointer with `dlsym(RTLD_NEXT, "open")` under `func_mutex`. Miyoo's rewrite leaves it out on one path (below). | Verified (macro); the omission is verified in the binary | PulseAudio `padsp.c` mirror above; `libpadsp.so` `real_open` |
| No public source for Miyoo's `libpadsp.so` or `audioserver` was found. The closest public project is [synthead/miyoo-mini-audio-latency-reduction](https://github.com/synthead/miyoo-mini-audio-latency-reduction), which replaced the stock `audioserver` with `audioserver.mod` plus `as_preload.so`. Onion removed those two files in `269ebd61`. | Verified (search and git history) | web search on 2026-11-29; `git show 269ebd61 --stat` |
| `audioserver` and `libpadsp.so` are Miyoo's stock binaries (same toolchain path, same strings `get pipe size failed.` / `new pipe size: %ld` in both), not Onion code. | Inferred | `strings` on both |

## What the shim intercepts

| Fact | Status | Source |
| --- | --- | --- |
| Exported hooks: `open`, `openat`, `open_oss`, `write`, `ioctl`, `ioctl_oss`, `close`. Also exported: `pipe_resize`, `systemms`, `sList` (the list of open fds it tracks). | Verified | `objdump -T libpadsp.so` |
| **Not** hooked: `open64`, `openat64`, `fopen`, `read`, `mmap`, `__open_2`. | Verified (absent from the dynamic symbol table) | `objdump -T libpadsp.so` |
| `open`, `open_oss` and `openat` all call `real_open(path, flags, mode)`. `openat` ignores its `dirfd`. | Verified | disassembly at `0x20f0`, `0x22e0`, `0x2314` |
| `real_open` intercepts `/dev/dsp`, `/dev/dsp1`, `/dev/adsp` and `/dev/audio` (the audio branch) and `/dev/fb0` (the frame-buffer branch, only when `PADSP_EN_FLIP` is set). Every other path, and the audio paths when `PADSP_NO_DSP` is set, go to the real `open`. | Verified | `real_open` `0x1b28`–`0x1c4c`; strings at `0x2524`–`0x2560`, `0x25c0` |
| The frame-buffer branch (`PADSP_EN_FLIP`) allocates a 640×480 surface with `MI_GFX`/`MI_SYS` and turns `FBIOPAN_DISPLAY` (`0x4606`) into `MI_GFX_BitBlit`. No Onion script sets `PADSP_EN_FLIP`, so this branch is unused in Onion. | Verified (code); unused is verified by `grep` over the repo | `real_open` `0x1db4`–`0x1f8c`, `ioctl` `0x17a4`–`0x19ac` |
| The shim has `NEEDED` entries on `libmi_common`, `libmi_sys`, `libmi_ao`, `libmi_gfx`, `libssgfx` and `libshmvar`. Its only constructor is the compiler's `frame_dummy`. | Verified | `objdump -p`, `.init_array` = `0x0e50` |
| Every process with the shim preloaded holds `/dev/mi_ao` because loading `libmi_ao.so`/`libmi_sys.so` as dependencies opens their device nodes. The shim's own code calls no `MI_AO` function. `stop_audioserver.sh` makes the same observation about `wpa_supplicant` and `udhcpc`. | Inferred (the MI libraries are on the device, not in the repo) | `objdump -T libpadsp.so` (no `MI_AO_*` import); `static/build/.tmp_update/script/stop_audioserver.sh:20` |

## How the shim talks to audioserver

| Fact | Status | Source |
| --- | --- | --- |
| Opening `/dev/dsp` (audio branch, `PADSP_NO_DSP` unset) runs `real open("/tmp/audio_fifo_server", O_RDWR, 0666)`, then `pipe_resize(fd, 512)` (`F_GETPIPE_SZ`/`F_SETPIPE_SZ` through `fcntl`). | Verified | `real_open` `0x1d0c`–`0x1d34`; `pipe_resize` `0x1a24` |
| If that succeeds, it also opens `/tmp/audio_fifo_ioctl_req` and `/tmp/audio_fifo_ioctl_res`, both `O_RDWR`, and records `{type 1, fd, req_fd, res_fd}` in `sList`. **The fd returned to the program is the `audio_fifo_server` fd itself.** | Verified | `real_open` `0x1f90`–`0x2020` |
| `write` on any fd goes to the real `write`. The shim does not touch the data, so PCM written to the "`/dev/dsp`" fd lands in `audio_fifo_server` unchanged. | Verified | `write` `0x15a0` |
| `ioctl` on a tracked audio fd goes to `dsp_ioctl`. It forwards `SNDCTL_DSP_RESET`, `SYNC`, `SPEED`, `STEREO`, `GETBLKSIZE`, `SETFMT`, `CHANNELS`, `POST`, `SETFRAGMENT`, `GETFMTS`, `GETCAPS`, `GETTRIGGER`, `SETTRIGGER`, `GETODELAY`, `GETOSPACE`, `GETISPACE` and `GETOPTR`. It answers `SETDUPLEX` (`0x5016`) with 0 locally, and returns `-1`/`EINVAL` for anything else, `GETIPTR` included. | Verified | `dsp_ioctl` `0x1230` (request constants compared there) |
| Request message (`send_ioctl`): 24 bytes written to `ioctl_req`: `u32 request`, `u8 arg[16]` (a copy of `*argp`, 4 to 16 bytes), `u32 arg_size`. Reply: 28 bytes read from `ioctl_res`: `i32 result`, `i32 errno`, `u8 arg[16]` copied back into `*argp`, plus 4 more bytes. | Verified (layout from offsets; field names are ours) | `send_ioctl` `0x0e68` |
| `audioserver` creates the three fifos (`mkfifo`, mode `0666`), opens the real `/dev/dsp` `O_WRONLY` (on a device with no OSS driver this presumably fails), configures `MI_AO` once from built-in defaults (48000 Hz, the value 2 for channels/mode), enables device and channel, sets the volume from `argv[1]` (muted below −59), then opens `audio_fifo_server` for reading. | Verified (calls and order); the meaning of the value 2 is inferred | `audioserver` `0x11008`–`0x111e8`; `.data` at `0x230d8` (`0xbb80` = 48000) |
| `audioserver` calls `MI_AO_SetPubAttr` exactly once, at start. Its ioctl thread only records `SPEED` and `CHANNELS` (or passes them to its own `/dev/dsp` fd) and writes the 28-byte reply. **A client's sample-rate and channel ioctls do not reconfigure the speaker.** | Verified (single call site); the effect on playback is inferred | `audioserver` `0x11100` (only `MI_AO_SetPubAttr` call), ioctl handler `0x11a90`–`0x11bb8` |
| It sends the PCM it reads to `MI_AO_SendFrame` and `MI_AO_QueryChnStat`, both resolved by `dlopen("/config/lib/libmi_ao.so")`. It stops when `/tmp/audioserver_quit` exists. | Verified (strings and imports); the read loop is inferred from them | `audioserver` strings, `dlopen` at `0x11e24`, `access` calls |
| Onion's C programs ask SDL_mixer for 48000 Hz, `AUDIO_S16LSB` (`32784` = `0x8010`), 2 channels, 4096-sample chunks, which matches `audioserver`'s fixed setup. | Verified | `src/common/utils/sdl_init.h:22,34` |
| Onion starts `audioserver` as `$miyoodir/app/audioserver $defvol` before MainUI, the game switcher and each launch, and puts `LD_PRELOAD=$miyoodir/lib/libpadsp.so` on the launch commands it writes to `cmd_to_run.sh`. | Verified | `static/build/.tmp_update/runtime.sh:217,225,316,327,640,915-917` |

## Why the Rust binary crashed

| Fact | Status | Source |
| --- | --- | --- |
| The shim stores the real `open` at a single slot (`.bss` `0x13158`). It fills that slot with `dlsym(RTLD_NEXT, "open")` only when it is null, and only on three paths: the generic pass-through (`0x1d84`), the recursion path (`0x1d9c`) and the frame-buffer branch (`0x2024`). | Verified | `real_open` |
| The audio branch at `0x1d0c` loads that slot and calls it (`blx r3`) with **no null check and no `dlsym`**. The two follow-up `open`s of the ioctl fifos (`0x1fc0`, `0x1fe4`) do the same. | Verified | `real_open` `0x1d0c`–`0x1d28`, `0x1fc0`, `0x1fe4` |
| Nothing fills the slot at load time: the only `.init_array` entry is `frame_dummy`. | Verified | `.init_array` `0x12ed0` = `0x0e50` |
| So in a process whose first shim `open`/`openat` is for `/dev/dsp`, the shim calls address 0: `SIGSEGV`, with the return address inside `real_open`. That matches "crashes inside `libpadsp.so`", seen from a shell and from an app launch. | Inferred from the verified code; the device's crash log was not captured | the rows above; [#13 results](https://github.com/urquiaernesto/Onion/issues/13) |
| The probe's `--dsp-probe` branch runs first in `main`. Before `libc::open("/dev/dsp")` it only calls `std::fs::read` on the WAV. | Verified | `prototype/device-port`: `src/main.rs:132-151`, `src/ao_probe.rs` `run_dsp` |
| Rust's `std` opens files with `open64` on `*-linux-gnu`, so no `std` file open reaches the shim. `libc::open` binds to the plain `open` symbol and does. | Verified for the probe's own reasoning (its comment says the shim hooks `open`, not `open64`); `std` using `open64` is from the Rust standard library's Unix `fs` code, not re-read in this session | `ao_probe.rs` `run_dsp` doc comment; `objdump -T libpadsp.so` |
| The vendor SDL imports the plain `open` (and `ioctl`). Its strings include `/dev/dsp`, `SDL_PATH_DSP` and the OSS driver names. In SDL 1.2, `SDL_Init` brings up video before audio, and the fbcon video driver opens `/dev/fb0` and tty devices with `open`. So a C SDL program has always loaded the slot (via the `/dev/fb0` → pass-through path, since `PADSP_EN_FLIP` is unset) before it opens `/dev/dsp`. | Verified for the imports and strings; the SDL init order is inferred from SDL 1.2 upstream, not re-read in this session | `objdump -T libSDL-1.2.so.0`; `strings libSDL-1.2.so.0` |
| Nothing else the program might be expected to provide matters to the shim. It uses its own `pthread_once` key and mutex, `getenv` for `PADSP_NO_DSP`/`PADSP_EN_FLIP`/`PADSP_DEBUG`, and `dlsym(RTLD_NEXT, …)` (`RTLD_NEXT` = `-1`, emitted as `mvn r0, #0`). It reads no SDL symbol or state. `write`, `ioctl`, `close` and `send_ioctl` each null-check and load their own pointers. | Verified | `function_enter` `0x0f4c`; `write` `0x1670`; `send_ioctl` `0x0f20`; `close` `0x2428`, `0x2440`; `ioctl` `0x18f8`, `0x1910` |

## What a Rust Port should do

1. **Write to the fifo directly (recommended).** `OpenOptions::new().read(true).write(true).open("/tmp/audio_fifo_server")`, then `write_all` 16-bit little-endian stereo PCM at 48000 Hz (convert or resample the WAV first if it is not already in that format). `O_RDWR` copies the shim and keeps `open` from blocking when no reader is attached, which `O_WRONLY` would do. This goes through `open64`, so it behaves the same with or without `libpadsp.so` preloaded and needs no FFI. **Inferred**: it reproduces exactly what the shim does for a client that sends no ioctls, and `audioserver` ignores rate and channel ioctls anyway.
2. **Keep the OSS path (fallback).** Before `libc::open("/dev/dsp", …)`, call `libc::open` once on any other path (for example `/dev/null`) and close it. That loads the shim's slot. After that, `ioctl` and `write` work as they do for SDL programs. This only works while `libpadsp.so` is preloaded. Without it, `/dev/dsp` is probably absent (no OSS driver), and the program gets `ENOENT` instead of sound.
3. **Do not use `MI_AO` directly while Onion runs.** `audioserver` and every preloaded process hold `/dev/mi_ao`, and `MI_AO_SetPubAttr` returns `0xa0052009` ([#13](https://github.com/urquiaernesto/Onion/issues/13)). The only way to free it is `stop_audioserver.sh`, which some emulator launchers use to save RAM.

Caveats for both fixes:

- **`audioserver` must be running.** Onion starts it before every launch, but launchers that call `stop_audioserver.sh` kill it.
- **Clients share one fifo.** Two writers would interleave their PCM. This is inferred: the server opens one fifo and has no per-client framing.
- **The shim sets the pipe size to 512 bytes** (rounded up by the kernel to one page), so writes block at the playback rate and latency stays low.

## Still to check on the device

- Run fix 1 with `change.wav` from `/mnt/SDCARD/miyoo/app/sound/` (check its rate and channel count first) and confirm the click is audible and correctly pitched.
- Capture the probe's crash (`dmesg` or a core) and confirm the faulting `pc` is 0, with `lr` inside `real_open` near offset `0x1d2c`.
- Check whether `/dev/dsp` exists on the device without the shim, and whether a WAV that is not 48 kHz stereo plays at the wrong speed through `audioserver`, as inferred above.
