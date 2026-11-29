# Rust toolchain for the Miyoo Mini

Research for [#5](https://github.com/urquiaernesto/Onion/issues/5), part of the map [#4](https://github.com/urquiaernesto/Onion/issues/4). Done on 2026-11-29 against `main` at `22a9c309`.

## Answer

Yes. Rust programs cross-compile for the Miyoo Mini family with the stock stable toolchain and the target `armv7-unknown-linux-gnueabihf`, linked by the cross GCC already in the `aemiii91/miyoomini-toolchain` image. The device runs glibc 2.28 and Linux 4.9.84, both above what Rust's `std` requires (glibc 2.17, kernel 3.2). Rust links against the image's SDL 1.2 and SigmaStar `mi_*` libraries with no extra search paths.

The image has no Rust in it today, so Rust has to be added: either in a derived image (`FROM aemiii91/miyoomini-toolchain` plus `rustup`) or beside it on the host. The derived image is the option tested here and the one recommended.

The cost is size. A `std` binary is about 0.3 MB with every stable shrinking option, against a median of about 30 KB for Onion's C programs.

Nothing here ran on a real device. "Runs" below means: executed under `qemu-arm` (CPU model `cortex-a7`) with the root filesystem extracted from stock Miyoo firmware as the loader and libc. The kernel underneath was the host's 6.8, not the device's 4.9.84. The device prototype still has to confirm it on hardware.

## How the facts were checked

Each fact is marked **Verified** (read from a primary source or measured here) or **Inferred** (reasoned from verified facts, not observed).

The measurements used:

- The real image `aemiii91/miyoomini-toolchain:latest`, digest `sha256:e5123590ad75d27f0f4c91196e3119a255cad45f3ae15243e29a8e0a2ec50132`, created 2026-01-20, run as `linux/amd64` under emulation on an Apple Silicon host.
- `rustup` installed inside that container: stable `rustc 1.100.1 (20ddd0171 2026-11-25)` and, for `build-std` only, `rustc 1.102.0-nightly (6181cc4f0 2026-11-28)`.
- Stock firmware images from [`anzz1/miyoomini-resources`](https://github.com/anzz1/miyoomini-resources) at `65857adac0cc`: `firmware/354/202306282128/miyoo354_fw.img` (Miyoo Mini Plus) and `firmware/283/202310271401/miyoo283_fw.img` (Miyoo Mini). Their squashfs partitions were extracted at the offsets given in each image's own upgrade script.
- `qemu-arm` 7.2 in a separate container, pointed at those extracted root filesystems.

## Target triple, CPU features and support tier

| Fact | Status | Source |
| --- | --- | --- |
| The SoC is a SigmaStar SSD202D: dual-core ARM Cortex-A7 up to 1.2 GHz, "Neon and FPU", embedded DDR3. | Verified | SSD202D product brief v0.1, `doc/SSD202D_pb_S_v01.pdf` in `anzz1/miyoomini-resources`; [linux-chenxing.org Miyoo Mini page](http://linux-chenxing.org/infinity2/miyoomini/) |
| Onion's C is compiled `-marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -march=armv7ve`. | Verified | `src/common/config.mk` |
| The matching Rust target is `armv7-unknown-linux-gnueabihf`. | Verified | Builds and runs, see below |
| That target is **Tier 2 with host tools**, described as "Armv7-A Linux, hardfloat (kernel 3.2+, glibc 2.17)". Prebuilt `std` comes from `rustup target add`. | Verified | [Platform support](https://doc.rust-lang.org/stable/rustc/platform-support.html); `tier: Some(2), host_tools: Some(true)` in the [target spec at tag 1.100.1](https://github.com/rust-lang/rust/blob/1.100.1/compiler/rustc_target/src/spec/targets/armv7_unknown_linux_gnueabihf.rs) |
| The target's baseline features are `+v7,+db,+dsp,+aclass,+perfmon,+vfp3d16,+thumb2`: ARM mode, hard float, VFPv3-D16, no NEON. | Verified | Same target spec |
| That baseline is a subset of what the Cortex-A7 has, so default-target code is safe on the device. | Inferred | Baseline vs. the datasheet; the default-target binaries ran under `qemu-arm -cpu cortex-a7` |
| `-C target-cpu=cortex-a7` works on stable and produces VFPv4 + NEON objects, the same attributes as the image's SDL. It affects only your own crates; the prebuilt `std` stays at baseline. | Verified | `readelf -A` on the test binary: `Tag_FP_arch: VFPv4`, `Tag_Advanced_SIMD_arch: NEONv1 with Fused-MAC` |
| On stable, ARM32 NEON intrinsics and runtime feature detection are unstable: `core::arch::arm::*` fails with E0658 (`stdarch_arm_neon_intrinsics`, rust-lang/rust#111800), `is_arm_feature_detected!` fails with E0658 (`stdarch_arm_feature_detection`, #111190), and `-C target-feature=+neon` prints "unstable feature specified". | Verified | Compiled on stable 1.100.1 in the container |

The last row matters for dependencies: a crate that switches on hand-written NEON when it sees `target_feature = "neon"` will not build on stable. Allium hits exactly this and uses nightly to get past it (its `.cargo/config.toml`).

## libc and kernel on the device

| Fact | Status | Source |
| --- | --- | --- |
| Miyoo Mini Plus stock firmware 202306282128 ships **glibc 2.28**: `/lib/libc-2.28.so`, banner "GNU C Library (GNU Toolchain for the A-profile Architecture 8.2-2018-08 (arm-rel-8.23)) stable release version 2.28". | Verified | Extracted rootfs of `miyoo354_fw.img` |
| Miyoo Mini stock firmware 202310271401 ships the same glibc 2.28. | Verified | Extracted rootfs of `miyoo283_fw.img` |
| The kernel is **Linux 4.9.84** SMP PREEMPT, built with GCC 8.2.1. | Verified | Version string in the decompressed kernel of `miyoo354_fw.img` |
| The rootfs has every system library a Rust `std` binary needs: `libc.so.6`, `libgcc_s.so.1`, `libpthread.so.0`, `libdl.so.2`, `librt.so.1`, `ld-linux-armhf.so.3`. | Verified | `ls` of the extracted `/lib` |
| Rust `std` requires glibc ≥ 2.17 and kernel ≥ 3.2 since Rust 1.64; the platform-support page states the same for this target today. | Verified | [Rust blog, 2022-08-01](https://blog.rust-lang.org/2022/08/01/Increasing-glibc-kernel-requirements/); platform support page, stable and nightly |
| So the device clears both minimums: 2.28 vs. 2.17, 4.9.84 vs. 3.2. | Inferred | The two rows above |
| The image's sysroot is also glibc 2.28 (`libc-2.28.so`), so what the linker sees matches the device. | Verified | `ls` of the sysroot in the image |
| A Rust binary linked against that sysroot requires glibc symbol versions up to exactly `GLIBC_2.28` (`fcntl@GLIBC_2.28`; `statx` and `getrandom` are weak). It needs nothing newer than the device has. | Verified | `readelf -V` and `--dyn-syms` on the test binary |
| Onion already depends on glibc 2.28 at runtime: the prebuilt `lib/libsqlite3.so` in the repo requires `GLIBC_2.28`. The C programs themselves need at most `GLIBC_2.17`. | Verified | `objdump -p lib/libsqlite3.so`; `readelf -V` on 31 C artifacts built in the image |
| The Miyoo Mini Flip (model 285) has the same libc. | Inferred | Not inspected: no 285 firmware was at hand. Allium's README says one set of binaries, built for glibc 2.28, runs on the Mini, Plus and Flip |
| Kernel-version fallbacks inside `std` (for syscalls newer than 4.9) work on the device. | Inferred | Promised by the kernel 3.2 minimum; not exercised, because qemu user mode uses the host kernel |
| `time_t` stays 32-bit: the `libc` crate keeps 64-bit `time_t` on 32-bit glibc as an opt-in (`libc_unstable_gnu_time_bits`), and the test binary binds no symbol newer than 2.28 (the 64-bit time symbols are 2.34). | Verified | `build.rs` on `rust-lang/libc` main; `readelf -V` |

Available RAM: the stock boot arguments on both firmwares set `LX_MEM=0x7f00000` (127 MB) and reserve a 21 MB `mma_heap` out of it. Verified from the upgrade script at the head of each firmware image.

## Linking with the cross GCC and against SDL 1.2 and `mi_*`

| Fact | Status | Source |
| --- | --- | --- |
| The image is Debian 10 (buster), `amd64` only, with `arm-linux-gnueabihf-gcc` 8.3.0 (Arm GNU Toolchain 8.3-2019.03), binutils 2.32, at `/opt/miyoomini-toolchain`. `CROSS_COMPILE` is exported from `/root/.bashrc`. | Verified | `gcc --version`, `ld --version`, Docker Hub tag listing, [`shauninman/union-miyoomini-toolchain`](https://github.com/shauninman/union-miyoomini-toolchain) at `cfcae3083679` |
| The image contains no `rustc`, `cargo` or `curl`. It has `wget`. | Verified | `which` in the container |
| `rustup` installs and runs in the image (its glibc 2.28 host is above the 2.17 the host toolchain needs). | Verified | Installed with `rustup-init -y --profile minimal --target armv7-unknown-linux-gnueabihf` |
| Pointing Cargo at the cross GCC is the whole linker setup. | Verified | See the config below |
| The result is a hard-float ARM EABI5 PIE with interpreter `/lib/ld-linux-armhf.so.3`, which is the device's loader path. | Verified | `file`, `readelf -l` |
| `#[link(name = "SDL")]`, `SDL_ttf`, `SDL_image`, `mi_sys` and `mi_gfx` resolve from the sysroot's `usr/lib` with no `-L` flag, and the binary gets the same `NEEDED` entries a C program gets (`libSDL-1.2.so.0`, `libmi_sys.so`, …). | Verified | `readelf -d` on the FFI test binary |
| The Onion run path carries over with one flag: `-C link-arg=-Wl,-rpath=/mnt/SDCARD/.tmp_update/lib`. | Verified | `RPATH` entry in `readelf -d` |
| The three `mi_*` libraries inspected (`mi_sys`, `mi_gfx`, `mi_common`) are hard-float ARMv7 objects built with Arm GCC 8.2.1, the same compiler as the device's libc. They need at most `GLIBC_2.17`. | Verified | `readelf -A`, `readelf -V`, `.comment` strings |
| The FFI binary loads against the device's own libraries: SDL and friends from `/customer/lib`, `mi_*` from `/config/lib`, libc from `/lib`. | Verified | `LD_TRACE_LOADED_OBJECTS=1` under `qemu-arm` with the extracted firmware partitions |
| `SDL_Init(SDL_INIT_VIDEO)` and `TTF_Init()` called from Rust return 0. | Verified | Under `qemu-arm` with the image sysroot and `SDL_VIDEODRIVER=dummy`; not against the device's SDL build, which needs the `mi_*` kernel drivers |
| `MI_SYS_Init` / `MI_GFX_Open` work from Rust on the device. | Inferred | They link and load; calling them needs the SigmaStar kernel drivers, so only hardware can confirm it |

The configuration that produced those binaries, in `.cargo/config.toml`:

```toml
[target.armv7-unknown-linux-gnueabihf]
linker = "/opt/miyoomini-toolchain/usr/bin/arm-linux-gnueabihf-gcc"
rustflags = [
  "-C", "link-arg=-Wl,-rpath=/mnt/SDCARD/.tmp_update/lib",
  "-C", "target-cpu=cortex-a7",
]
```

One link out of about twenty failed with `collect2` receiving a segmentation fault. Four immediate reruns of the same build succeeded. It was not reproduced and happened under x86-64 emulation, so it is most likely the emulator, but it is recorded here in case it shows up in CI on real `amd64`.

### Prior art

[Allium](https://github.com/goweiwen/Allium) (`f8e4079fc38d`, pushed 2026-11-13) is a launcher for the Miyoo Mini, Plus and Flip written in Rust. Verified from its repository:

- It builds for `armv7-unknown-linux-gnueabihf` and pins `GLIBC_VERSION := 2.28` (`Makefile`).
- It does not link with the cross GCC: it uses `cargo zigbuild`, and takes the `mi_*` libraries from the same `my283.tar.xz` bundle the Onion toolchain is built from.
- It runs on nightly, with `-C target-cpu=cortex-a7 -C target-feature=+neon,+vfp4`.
- Its release profile is `strip = true`, `opt-level = "s"`, `lto = true`, `codegen-units = 1`.
- It draws to the framebuffer and does not use SDL, so it is no precedent for SDL 1.2 from Rust.

## Binary size

All sizes are bytes, for the armv7 target, measured in the image.

The Rust test program uses a `HashMap`, `std::env::args`, `println!` with `Debug` formatting, a spawned thread and a file read. It is a floor for a `std` program, not a typical Port.

| Build | Size |
| --- | ---: |
| C `printf` hello, `-Os`, stripped (GCC 8.3) | 5,588 |
| Rust stable, default `--release`, not stripped | 517,424 |
| `strip = true` | 363,728 |
| `strip` + `panic = "abort"` | 355,536 |
| `strip` + `opt-level = "s"` (`"z"` gives the same) | 359,632 |
| `strip` + `lto = true` + `codegen-units = 1` | 330,960 |
| `strip` + `opt-level = "z"` + `lto` + `codegen-units = 1` + `panic = "abort"` | 318,676 |
| FFI test (SDL + `mi_*`), `opt-level = "s"` + the rest of the row above | 285,840 |
| Rust stable, `-C prefer-dynamic`, `strip`, `opt-level = "s"` | 22,084 |
| … plus the shared `libstd-*.so` it needs, once (stripped; 2,591,488 as shipped) | 1,191,168 |
| Rust nightly, `-Zbuild-std=std,panic_abort`, `z` + `lto` + `codegen-units = 1` + `abort` | 269,496 |
| Same, plus `-Zbuild-std-features=optimize_for_size` | 95,992 |

All of the Rust variants above ran correctly under `qemu-arm`. Verified.

For comparison, building Onion's C in the same image gave 31 artifacts (30 programs and `libgamename.so`) totalling 1,456,460 bytes: smallest `axp` at 5,564, median about 30,000, largest `tweaks` at 231,184. Verified. (`infoPanel` and `jpg2png` failed in this ad hoc per-directory build and are not in the total; the cause was not investigated.)

What that means for 34 Ports:

- **Stable, static `std`, every profile option**: about 0.3 MB each, so roughly 10 to 11 MB against 1.5 MB today. Inferred by multiplying the measured floor; real Ports will be larger.
- **Stable, shared `std`** (`-C prefer-dynamic`): tens of KB per program plus one 1.2 MB `libstd-<hash>.so` in `/mnt/SDCARD/.tmp_update/lib`. It also shares `std`'s code pages between running processes. Costs: it cannot be combined with `panic = "abort"` (the shipped `libstd.so` is built for unwinding; the build fails with "the linked panic runtime `panic_unwind` is not compiled with this crate's panic strategy `abort`"), LTO cannot reach into `std`, and every binary must come from the exact same toolchain as the `.so`. Verified by building and running it.
- **Nightly, `build-std`**: the only route that gets a `std` binary under 100 KB. Passing `-Zbuild-std-features` replaces the default feature list (`backtrace`, `panic-unwind`) per the [Cargo unstable docs](https://doc.rust-lang.org/nightly/cargo/reference/unstable.html#build-std-features), so backtraces go too. It needs a pinned nightly and added 2 min 13 s to a clean build under emulation. Verified.
- **One multi-call binary** (BusyBox style) would share `std` on stable, but the SD card is FAT32 ([Onion install guide](https://github.com/urquiaernesto/Onion/blob/main/website/docs/02-installation/01-fresh-install.mdx)), which has no symlinks or hard links, so 34 names would mean 34 copies or wrapper scripts. Inferred; not tested.

RAM use was not measured. Whether size matters enough to justify nightly or a shared `std` is a decision for the architecture ticket; the SD card itself is not short of space.

## Inside the Docker image or beside it

Constraints, all verified:

- `aemiii91/miyoomini-toolchain` is published on Docker Hub by Upstream's maintainer. The Fork cannot push to it, and no public Dockerfile for it was found (it adds SQLite, GoogleTest and locale steps on top of Shaun Inman's image, per `docker history`).
- The `Makefile` uses it as `TOOLCHAIN := aemiii91/miyoomini-toolchain:latest` for `make with-toolchain`, and `.github/workflows/build.yml` runs the build job inside it.
- It is `amd64` only. On an Apple Silicon host it runs emulated: a clean release build of the test program took 5.6 s, `build-std` 2 min 13 s.
- Stable Rust with the armv7 `std` adds 726 MB on disk (minimal profile). Nightly with `rust-src` adds another 776 MB.

Options:

1. **Derived image** (recommended). A Dockerfile in the Fork: `FROM aemiii91/miyoomini-toolchain@sha256:…`, then `rustup-init` with `--profile minimal --target armv7-unknown-linux-gnueabihf`, published to the Fork's registry, with `TOOLCHAIN` and `build.yml` pointed at it. C and Rust build in one container with one linker, which is what coexistence in the `Makefile` needs. This is the setup every measurement above came from, minus the Dockerfile itself.
2. **Beside it, on the host**, the way Allium does it: host `rustup`, `cargo zigbuild --target armv7-unknown-linux-gnueabihf.2.28`, and the device libraries unpacked for the linker. Native speed on an Apple Silicon Mac and no image to maintain, but a second linker that differs from the one linking the C, and unverified here for SDL 1.2.
3. **Both**: the derived image for `make` and CI, and plain host `cargo check` / `cargo test` / `clippy` for everyday work, which need no cross linker at all for code that does not touch the device libraries. Inferred.

Whichever is chosen, pin the base image by digest instead of `:latest`, and pin the Rust version in `rust-toolchain.toml`, so a toolchain update cannot change the binaries silently.

Shaun Inman publishes the same toolchain for `aarch64` hosts ([`miyoomini-toolchain-buildroot-aarch64`](https://github.com/shauninman/miyoomini-toolchain-buildroot-aarch64), release v0.0.3). An `arm64` variant of the image would avoid emulation on Apple Silicon. Not tested.

## Found along the way

These are outside the ticket's question but bear on other decisions on the map.

- **SIGPIPE.** A Rust program ignores `SIGPIPE` by default. When its stdout is a closed pipe, `println!` panics ("failed printing to stdout: Broken pipe") and the process exits with 101, or dies with `SIGABRT` (134) under `panic = "abort"`. The C programs die silently from the signal. Observed when piping the test binaries into `head -1`. This is a Parity difference for any Port used in a shell pipeline.
- **Panics change exit status and stderr.** 101 with a message on stderr, or 134 with `panic = "abort"`. Scripts that test a program's exit code will see values the C never produced.
- **The device's SDL is not a stock SDL 1.2.** `libSDL-1.2.so.0.11.4` in the firmware links `libmi_common`, `libmi_sys`, `libmi_disp`, `libmi_panel`, `libmi_gfx`, `libmi_divp`, `libmi_ao` and `libshmvar`. Onion ships its own copy in `static/build/miyoo/lib` and puts it on `LD_LIBRARY_PATH` in `runtime.sh`. A desktop SDL 1.2 can stand in for compile checks, not for behaviour.
- **`unsafe` is unavoidable at the edges.** Both SDL 1.2 and `mi_*` are reached through `extern "C"` declarations. Whether a maintained SDL 1.2 binding crate exists was not researched here.
