# Building every package Onion ships for the device, and which can go to their latest version

Research note. It answers three questions for the Fork's own build of Onion (issue #3, "Rebuild RetroArch, cores and bundled tools at their latest versions", and issue #120, "Make Device Target the one source of a device build's CPU settings"): **what exactly is the target** every device binary must be compiled for, with every parameter a build needs; **what does Onion ship**, every package and binary except RetroArch, the libretro Cores and the Stock firmware's own files; and, for each, **how to build it for that target and whether it can go to its latest upstream version**. The security inventory of the first version of this note (versions, CVEs, network exposure, ranking) is kept, in sections 2, 5 and 7, because it orders the build plan.

- **Date**: 2026-12-04
- **Subject**: the Fork's `main` at `8443024d` (`static/build`, `static/dist`, `static/packages`, `static/configs`, root `lib/`, `Makefile`, `src/`, submodule pins), plus the build work not yet on `main`: the Rust workspace and Ports on `integration/wave-1` (PR #83), the Core recipe on `integration/cores-1`, the BusyBox recipe on `integration/busybox-1` (PR #136).
- **Sources**: the binaries themselves (`arm-linux-gnueabihf-readelf -A/-V/-d/-l/-p .comment`, `strings`, Go build info) over all 557 ELF files outside `static/build/RetroArch`; the two toolchain images, opened with `docker run` (Upstream's `aemiii91/miyoomini-toolchain@sha256:e5123590…` through the Fork's derived `ghcr.io/urquiaernesto/onion-toolchain:197387a47cbc2b1f`, and the Fork's Debian 10 image `onion-cores-build:e806ca869024fc20`); one throwaway Rust binary built in the derived image to read what `target-cpu=cortex-a7` emits; official upstream armv7 binaries downloaded to a scratch directory and read, never run; the git history of this repository and of the integration branches; the issues (`gh issue view 3/4/120`); the projects' release pages, tags, build files and changelogs (`gh api`, raw files at the release tag); NVD, GitHub's advisory database and the projects' security pages for the CVEs. Nothing was run on the device, and the device was not contacted.
- **Kinds of statement**, as in the sibling notes: **read** means I read it in a binary, in source, in an image, in git history or on a primary page; **claim** means a commit message, PR or doc says it and I did not verify it; **inference** means it is my conclusion.

## Answer in short

1. **The exact target** is a dual Cortex-A7, ARMv7-A with the Virtualization extension (`armv7ve`: integer divide in ARM state), VFPv4-D32 with NEON, hard-float, ARM state; glibc 2.28 is the ceiling for symbol versions, libstdc++ 6.0.25 (GCC 8, `GLIBCXX_3.4.25`, `CXXABI_1.3.11`) for C++, and the kernel is 4.9.84. Section 1 has every parameter with its source; the flags are `-marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard` for GCC and `--target armv7-unknown-linux-gnueabihf -C target-cpu=cortex-a7` for Rust.
2. **The flags must always be explicit.** Neither toolchain defaults to the target: Upstream's GCC 8.3 defaults to `-march=armv7-a+simd -mfpu=neon` (VFPv3, no integer divide) and Debian 10's GCC 8.3 to `-march=armv7-a+fp -mfpu=vfpv3-d16 -mthumb` (no NEON). **read**: `gcc -Q --help=target` in each image. That is why 163 of the 557 ELF files on the card miss the target: 105 carry Upstream's default (VFPv3, NEON, no divide), 39 Debian's (VFPv3-D16, no NEON), and the other 19 are builds without the divide attribute, the two ARMv6 Core files left out of the inventory, the Wi-Fi kernel module, an ARMv8-attributed 7-Zip, Go's File Browser, a truncated plugin and **one x86-64 binary** (`bin/adv/advd2`, which cannot run on the device). 394 carry the full A7 set. **read**: section 6, step 2.
3. **`-C target-cpu=cortex-a7` gives Rust the full A7 set**: a binary built with it in the derived image records `Tag_FP_arch: VFPv4`, `NEONv1 with Fused-MAC`, `Tag_DIV_use: Allowed in v7-A with integer division extension` and Virtualization, and needs `GLIBC_2.28` at most. That closes the open question of the CPU note. **read**: section 1.3.
4. **Inventory: 90 packages.** 48 are third-party (47 projects plus a glibc fragment; 11 more than the first version of this note, from `static/packages`, the submodules and BusyBox), and 42 are Onion's own: the 33 programs in `src/`, of which **10 are already Rust Ports** on `integration/wave-1` (PR #83, open, not on `main`) and 23 are still C, plus SearchFilter and 8 prebuilt helpers. **read**: sections 2.1 and 2.2.
5. **Which third-party packages can go to their latest version** (section 3.3): **19 yes** with the standard recipe, **16 yes with caveats** (a compatibility test, a lost fork, a dependency chain, a Miyoo-specific SDL, or a compiler newer than GCC 8), **9 no** (retire, delete or closed/unmaintained), and **4 are already at their latest**. Two caveats stand out: poppler 26.12 needs C++23 and CMake 3.28, which GCC 8 cannot do; OpenSSL 4.x changes the SONAME to `libssl.so.4`, so either every consumer is rebuilt with it or OpenSSL 3.5 LTS is used as a drop-in.
6. **Official upstream armv7 binaries mostly do not meet the target**: `jq-linux-armhf` 1.8.2 is static, VFPv3-D16, no divide; 7-Zip 26.06 `linux-arm` is attributed "FP for ARMv8"; only File Browser's Go binary is fine to ship as it is, but Go records no ARM attributes, so #120's check needs a Go rule. **read**: section 3.2.
7. The security findings of the first version stand (sections 5 and 7). **Five network services are opt-in, all off by default, all run as root, and all default to no authentication when switched on**: SSH (Dropbear, root with a blank password), FTP (bftpd, anonymous with write access to the card), HTTP (File Browser on port 80, `noauth`), Telnet (Stock BusyBox `telnetd`, no login), Samba (`onion`/`onion`, guest account `root`); VNC (port 5900) has no password at all (**read**: `update_networking.sh`, `static/configs/.tmp_update/config/*`, Onion's docs; section 7.0). **Two network clients run without being asked whenever Wi-Fi is on**: the OTA check (`curl -k` to `api.github.com`) and, with the clock toggle on, the time sync (`curl` to `worldtimeapi.org` over plain HTTP, then `ntpdate`). **Every HTTPS call Onion makes disables certificate checks** (`curl -k`, `wget --no-check-certificate`), and the OTA bootstrap pipes a downloaded script into `sh` (**read**: `ota_update.sh:102,116-118,191`, `update_networking.sh:111,531-542`). One open question is settled: BusyBox 1.38's `wget` (PR #136) has HTTPS, verifying certificates when it can run `openssl s_client` and not verifying with its internal TLS (section 7.15).

**Ranked recommendation** (value of updating = exposure × staleness ÷ effort; reasoning in section 5), unchanged; section 4 turns it into a build plan:

| Rank | Component | Why |
|---|---|---|
| 1 | File Browser 2.26.0 → 2.63.23 | Listens on `0.0.0.0:80` as root over the whole card, `noauth` by default; 42 GitHub advisories cover 2.26.0, several critical; upstream ships a static `linux-armv7` binary, so effort is a download plus a config check. |
| 2 | Dropbear 2022.83 → 2026.94 | Root SSH, blank root password in no-auth mode, legacy algorithms (`diffie-hellman-group1-sha1`, `ssh-dss`); four years of server fixes (2024.84–2026.93); the source of the shipped `-MM` build is gone (404), so the next build has to be reproducible anyway. Easy build. |
| 3 | TLS client path: curl 8.1.0-DEV + OpenSSL 3.2.0-dev, and `wget` (OpenWrt uclient-fetch + mbedTLS 2.2.1) | Runs automatically; 60 curl advisories apply to 8.0.1/8.1.0, OpenSSL is a 2023 dev snapshot, mbedTLS 2.2.1 dates from 2015. The value is in shipping a CA bundle and removing `-k`/`--no-check-certificate` and the `curl \| sh` bootstrap, and in retiring uclient-fetch/mbedTLS by moving its callers to curl (Upstream PR 1958 proposes this for OTA). Medium. |
| 4 | bftpd 3.7 (2012) → 6.7 | Anonymous write to the card when on; CVE-2020-6835 (heap off-by-one, CVSS 9.8), CVE-2017-16892, CVE-2020-6162 apply. Plain Makefile, easy. |
| 5 | wpa_supplicant 2.6 (2016, vendor build) → 2.12.1 | Always running when Wi-Fi is on; KRACK (CVE-2017-13077/-13078/-13079/-13080/-13081/-13086/-13087/-13088) and CVE-2018-14526 apply unless the vendor backported them, which cannot be checked. Medium–hard: MainUI drives it through `wpa_cli` and it must keep the `8188fu` driver working. |
| 6 | Samba 4.18.1 → 4.25.2 | Opt-in, LAN, root; CVE-2023-34966, CVE-2023-3961, CVE-2023-4091, CVE-2023-3347 apply to a standalone file server. Hard to cross-build (waf, krb5, GnuTLS). |
| 7 | jq 1.6 → 1.8.2 | Parses JSON fetched over unverified TLS; CVE-2024-23337, CVE-2025-48060, CVE-2026-32316, CVE-2026-33947, CVE-2026-39956 reach 1.6 by their stated ranges. Easy. |
| 8 | dnsmasq 2.89 / hostapd 2.10 | Only during netplay hotspot; dnsmasq has a 2026 batch of DNS/DHCP CVEs. Easy / medium. |
| 9 | 7-Zip 22.01 → 26.06 | Extracts OTA zips fetched over unverified TLS; CVE-2023-31102, CVE-2024-11477, CVE-2025-11001 class issues. Easy–medium. |
| 10 | LibVNCServer 0.9.14 → 0.9.15 | Opt-in, unauthenticated by design (Onion's docs say so); updating the library does not fix that. Easy. |
| 11 and below | ntpdate, rsync, sqlite3, OpenSSH `sftp-server`, iw/libnl, fsck.fat, the local-media stacks (FFmpeg, ffplay, poppler, Parasyte, ScummVM, AdvanceMAME) and the standalone emulators and apps of `static/packages` | No listener, or input only from files on the card. Update opportunistically. |

Also worth doing, at no build cost: delete `libjbig2dec.so*`, `libgumbo.so*` (no ELF needs them) and `bin/adv/advd2` (x86-64), drop `miyoo/lib/libwifi_api.so` (needs `GLIBC_2.29`, linked by nothing), replace the truncated `gpu_peops.so` of the PCSX standalone package, and decide what to do with the global `LD_LIBRARY_PATH` entry for `lib/parasyte` (section 7.26).

## 1. The exact target

### 1.1 Every parameter a device build needs

| Parameter | Value | Kind | Source |
|---|---|---|---|
| CPU | 2× Cortex-A7 r0p5 (`part 0xc07`), features `neon vfpv3 vfpv4 vfpd32 idiva idivt lpae` | read | `integration/cores-1:docs/research/device-scan-2026-12-01/0-cpu-busybox.txt`; `integration/cores-1:docs/research/compiling-for-the-miyoo-mini-plus-cpu.md` §1.1 |
| GCC CPU flags | `-marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard`. `-march=armv7ve+simd` (as RetroArch, DinguxCommander, st and `jpg2png` spell it) is the same when `-mfpu=neon-vfpv4` is given; `-mcpu=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -marm` is the short form | read | #120 comment of 2026-12-04; `integration/busybox-1:third-party/busybox/build-busybox.sh:80`; `integration/cores-1:third-party/cores/build-core.sh:244`; `src/common/config.mk:54`; GCC 8.3 "ARM Options" (CPU note §1.2) |
| On every compile **and** link line | yes: LTO generates code at link time with the link line's flags | read | `build-busybox.sh:265-270` (comment and `cc-wrapper`) |
| Rust target | `armv7-unknown-linux-gnueabihf`, `rustflags = ["-C", "target-cpu=cortex-a7", "-C", "link-arg=-Wl,-rpath=/mnt/SDCARD/.tmp_update/lib"]`, linker `/opt/miyoomini-toolchain/usr/bin/arm-linux-gnueabihf-gcc` | read | `integration/wave-1:.cargo/config.toml:4-10` |
| Rust toolchain | stable 1.100.1, profile minimal, target installed from `rust-toolchain.toml` | read | `integration/wave-1:rust-toolchain.toml:4-8`, `Dockerfile:32-44` |
| Rust release profile | `opt-level = "s"`, `lto = true`, `codegen-units = 1`, `strip = true`, `panic = "abort"`; built `cargo build --release --locked --target armv7-unknown-linux-gnueabihf --workspace --exclude frames` | read | `integration/wave-1:Cargo.toml:44-50`, `ports.mk:31` |
| Go | `CGO_ENABLED=0 GOOS=linux GOARCH=arm GOARM=7` (hard-float VFP, static) | read | File Browser's official armv7 binary: `build CGO_ENABLED=0`, `GOARCH=arm`, `GOARM=7`, `go1.26.5` in its build info; its `.goreleaser.yml` (`CGO_ENABLED=0`, `goarm: "7"`) |
| ABI and loader | ARM EABI5, hard-float (`Tag_ABI_VFP_args: VFP registers`), interpreter `/lib/ld-linux-armhf.so.3` | read | `readelf -l` of every dynamic binary in `static/build` |
| glibc ceiling | **2.28**: the device has `/lib/libc-2.28.so` and its siblings (`ld`, `libcrypt`, `libdl`, `libm`, `libpthread`, `libresolv`, `librt`), **no `libutil.so.1`** | read | `integration/cores-1:docs/research/device-scan-2026-12-01/2-firmware-libs.txt` (`## /lib`) |
| C++ runtime ceiling | `libstdc++.so.6.0.25` (GCC 8): at most `GLIBCXX_3.4.25`, `CXXABI_1.3.11`; `libgcc_s.so.1` on the device | read (file); inference (the CXXABI number is GCC 8's) | same scan; `integration/cores-1:third-party/cores/check-core.sh:97-108` refuses `GLIBCXX` > 3.4.25 |
| What the card already needs | every ARM ELF outside `RetroArch/` needs at most `GLIBC_2.28` **except `miyoo/lib/libwifi_api.so`, which needs `pow@GLIBC_2.29`** and so cannot load on the device; no ELF on the card links it (`grep -l libwifi_api` over `static/build` and `lib/` finds nothing) and Stock has its own in `/customer/lib`. The compilers recorded in `.comment` are Arm GNU 8.2/8.3/9.2, GNU 7.3.0 (objects in MainUI), Debian 8.3.0, Debian 10.2.1 (static `sftp-server`), OpenWrt/Linaro 6.4.1, Ubuntu 9.4.0 (objects in two vendor libraries), Ubuntu/Linaro 5.4.1 (DraStic), Raspbian 6.3/8.3 (two Core files) | read | `readelf -V`, `objdump -T`, `readelf -p .comment` over the 557 files (section 6, step 2); scan `2-firmware-libs.txt:111` |
| Kernel | 4.9.84, built 2023-06-28 with "GNU Toolchain for the A-profile Architecture 8.2-2018-08" | read | scan `1-system.txt`, `0-cpu-busybox.txt` |
| Kernel headers in both toolchains | **4.19**: `LINUX_VERSION_CODE 267008` (4.19.0) in Upstream's sysroot, `267028` (4.19.20) in Debian 10's | read | `linux/version.h` in each image |
| Toolchain A (Upstream image) | `aemiii91/miyoomini-toolchain@sha256:e5123590ad75d27f0f4c91196e3119a255cad45f3ae15243e29a8e0a2ec50132` (served as `latest` on 2026-11-30, built 2026-01-20), linux/amd64 only. GCC `GNU Toolchain for the A-profile Architecture 8.3-2019.03 (arm-rel-8.36) 8.3.0`, configured `--with-arch=armv7-a --with-fpu=neon --with-float=hard`; sysroot `/opt/miyoomini-toolchain/arm-linux-gnueabihf/libc` with glibc 2.28 and libstdc++ 6.0.25. `/root/setup-env.sh` sets `CROSS_COMPILE=/opt/miyoomini-toolchain/usr/bin/arm-linux-gnueabihf-`, `PREFIX=/opt/miyoomini-toolchain/usr/arm-linux-gnueabihf/sysroot/usr`, `UNION_PLATFORM=miyoomini` | read | `.github/scripts/in-toolchain.sh:10-19,30` (`--cross` sources `/root/.bashrc`); the image; `integration/wave-1:Dockerfile:16-18`. `Makefile:51` still names the unpinned `:latest` |
| Toolchain A's sysroot libraries | SDL 1.2.15 (`SDL_PATCHLEVEL 15`, `libSDL-1.2.so.0.11.4`), SDL_image 1.2.so.0.8.4, SDL_mixer 1.2.so.0.12.0, SDL_ttf 2.0.so.0.10.1, freetype 6.17.1, libpng 1.2.56 and 1.6.37, zlib, `libmi_{ai,ao,common,disp,divp,gfx,ipu,panel,sed,sys,vdec,venc,wlan}`, `libshmvar`, `libgamename`, `libcjson`, `libssgfx`, `libtmenu`, `libwifi_api`; pkg-config files for sdl, SDL_image/mixer/ttf, freetype2, libpng, zlib; **no** OpenSSL, curl, ALSA headers or SQLite in the sysroot (SQLite 3.39.0 is built by `/root/setup-sqlite.sh`) | read | `ls` of the sysroot in the image |
| The same libraries on the device | `libmi_*` and OpenSSL 1.0.0 in Stock's `/config/lib`; SDL 1.2 family, ALSA, freetype, libpng in `/customer/lib`; Onion ships its own copies in `miyoo/lib` and `.tmp_update/lib` | read | scan `2-firmware-libs.txt` (`## /config/lib`, `## /customer/lib`); `static/build/miyoo/lib` |
| Toolchain B (Debian 10 image) | `debian:buster@sha256:58ce6f12…` with `gcc-8-arm-linux-gnueabihf` (`Debian 8.3.0-2`), `libc6-dev-armhf-cross` (glibc 2.28, libstdc++ 6.0.25); native arm64, so it runs on the development Mac without emulation; no SDL or `libmi_*` | read | `integration/busybox-1:third-party/busybox/Dockerfile:15-34`; `integration/cores-1:third-party/cores/Dockerfile`; the image |
| Compiler defaults (why flags must be explicit) | A: `-march=armv7-a+simd -mfpu=neon -marm -mfloat-abi=hard` (VFPv3 + NEON, no divide). B: `-march=armv7-a+fp -mfpu=vfpv3-d16 -mthumb -mfloat-abi=hard` (no NEON, Thumb-2) | read | `arm-linux-gnueabihf-gcc -Q --help=target` in each image |
| Optimisation level | no single level yet; #120 asks for an explicit level per program, chosen by measurement on the device. Today: Onion's C at `-O0` (GCC's default) except `axp`, `read_uuid`, `keymon`, `jpg2png` (`-Os`) and `clock` (`-Os -flto`); Rust `opt-level="s"`; RetroArch `-Ofast -ffast-math -flto`; BusyBox `-O2`, which won its device measurement (least maximum RSS within 3 % of the least CPU time) | read | `src/common/config.mk:54` (no `-O`), `src/axp/Makefile:4`, `src/read_uuid/Makefile:4`, `src/keymon/Makefile:10`, `src/jpg2png/Makefile:12`, `src/clock/Makefile:7`; CPU note §2.1 (`OnionUI/RetroArch-patch src/Makefile.miyoomini`); `build-busybox.sh:19-28`; #120 comment |
| Library search path | `-Wl,-rpath=/mnt/SDCARD/.tmp_update/lib` (the C uses `$(LIB)`, the Rust the literal path); `runtime.sh` adds `lib/parasyte` last to the global `LD_LIBRARY_PATH` | read | `src/common/config.mk:54`; `.cargo/config.toml:8`; `runtime.sh:4` |

### 1.2 Linking: static or dynamic

| Case | Guidance | Kind | Source |
|---|---|---|---|
| C programs, default | Dynamic against the device's glibc 2.28. A static glibc breaks name resolution (NSS), which `wget`, `nslookup`, curl, Dropbear, bftpd, dnsmasq and rsync need | read (BusyBox's reason); inference (the list) | `integration/busybox-1:third-party/busybox/check-busybox.sh` ("a static glibc breaks the name resolution of wget and nslookup (NSS)") |
| `libutil` | The device has none; either link it statically (`-Wl,-Bstatic,-lutil,-Bdynamic`, as `st` does) or ship glibc 2.28's own `libutil.so.1` from toolchain B instead of today's OpenWrt one (row 37) | read | `OnionUI/app-Terminal config.mk:13`; scan `2-firmware-libs.txt` |
| C++ | With GCC 8, `GLIBCXX` stays ≤ 3.4.25 by itself and dynamic `libstdc++.so.6` is fine. With any newer GCC, link `-static-libstdc++ -static-libgcc`, as the Cores recipe and libretro's `classic_armv7_a7` branch do | read | `check-core.sh:97-108`; CPU note §2.4 |
| Shared libraries Onion ships | Keep the upstream SONAME (`libcurl.so.4`, `libssl.so.3`, `libsqlite3.so.0`, `libnl-3.so.200` …) so that existing consumers keep loading; a SONAME change means rebuilding every consumer in the same change | inference | `readelf -d` consumer lists in section 7 |
| Go | Static (`CGO_ENABLED=0`); glibc does not matter | read | File Browser build info |
| Rust | `std` links glibc dynamically (`NEEDED libc.so.6`, `libgcc_s.so.1`, `librt`, `libpthread`, `libdl`, `ld-linux-armhf.so.3`) and needs `GLIBC_2.28` at most; Rust code itself is static per Port (ADR 0005) | read | test binary, section 1.3; `docs/adr/0005-ports-are-separate-binaries-in-a-workspace-outside-src.md` |
| Fully static C | Acceptable for tools with no name resolution (jq, 7-Zip, `sftp-server` today); the binary still has to carry the A7 attributes | inference | `sftp-server` is static today (section 7.3) |

**Kernel 4.9 under 4.19 headers (inference).** Both toolchains carry 4.19 headers and glibc 2.28, which wraps `statx` (Linux 4.11). A configure script that finds a syscall in the headers may use it, and the device returns `ENOSYS`. Programs must fall back at run time, or be configured not to use such calls; a smoke test on the device catches it.

### 1.3 What `target-cpu=cortex-a7` gives Rust

Built in the derived image, `rustc 1.100.1 --edition 2021 -O --target armv7-unknown-linux-gnueabihf -C target-cpu=cortex-a7 -C linker=/opt/miyoomini-toolchain/usr/bin/arm-linux-gnueabihf-gcc` on a 5-line program with floating point and division records (**read**, `readelf -A`): `Tag_CPU_name: "7-A"`, `Tag_CPU_arch: v7`, `Tag_FP_arch: VFPv4`, `Tag_Advanced_SIMD_arch: NEONv1 with Fused-MAC`, `Tag_ABI_VFP_args: VFP registers`, `Tag_DIV_use: Allowed in v7-A with integer division extension`, `Tag_Virtualization_use: TrustZone and Virtualization Extensions`; newest symbol `GLIBC_2.28`. The CPU name alone is therefore enough; no `-C target-feature` is needed. (`rustc --print cfg` still lists no `target_feature` for this target on stable, which is why the CPU note could not tell.)

### 1.4 How to verify a built ELF

What BusyBox's and the Cores' checks already do, and what #120's CI check will do for every device ELF (**read**: `check-busybox.sh`, `check-core.sh`):

```sh
R=arm-linux-gnueabihf-readelf
$R -A bin | grep -E 'Tag_CPU_arch: v7$|Tag_FP_arch: VFPv4$|Tag_Advanced_SIMD_arch: NEON|Tag_ABI_VFP_args: VFP registers|Tag_DIV_use: Allowed|Tag_Virtualization_use: .*Virtualization'   # all six must match
arm-linux-gnueabihf-objdump -T bin | grep -o 'GLIBC_[0-9.]*' | sort -V | tail -1     # at most GLIBC_2.28
arm-linux-gnueabihf-objdump -T bin | grep -oE '(GLIBCXX|CXXABI)_[0-9.]*' | sort -V | tail -2   # at most GLIBCXX_3.4.25 / CXXABI_1.3.11
$R -l bin | grep interpreter      # /lib/ld-linux-armhf.so.3 (dynamic programs)
$R -d bin | grep -E 'NEEDED|RPATH|RUNPATH'   # every NEEDED on the device or in .tmp_update/lib
```

`Tag_CPU_name` reads "7-A", not "7VE", in a linked binary, because glibc's start files are built for `armv7-a`; the divide and Virtualization tags are what tell an A7 build apart (comment in `check-busybox.sh`). Two cases need their own rule in #120's check (**inference**): Go binaries record no ARM attributes at all (File Browser: `readelf -A` prints nothing), so the check reads `GOARM=7` from the Go build info instead; and 7-Zip's AES/SHA code is compiled per function with `__target__("fpu=crypto-neon-fp-armv8")` and chosen at run time (`C/AesOpt.c:679`), which raises the binary's FP attribute to "FP for ARMv8" even when everything else is A7.

## 2. Inventory

### 2.1 Third-party components

"Net" is network exposure on the device. "Build" is the cross-build difficulty for armhf Cortex-A7 against glibc 2.28 (section 1); section 3.3 has the recipe for each row. Versions marked ~ are bounded, not exact.

| # | Component | Path(s) (under `.tmp_update` unless a full path is given) | Shipped | Latest (2026-12-04) | CVEs that apply (selection; section 7) | Net | Build | Recommendation |
|---|---|---|---|---|---|---|---|---|
| 1 | File Browser | `bin/filebrowser` | 2.26.0, Go 1.21.0, static | v2.63.23 (2026-07-27) | 42 GHSA/CVE cover 2.26.0, e.g. CVE-2026-29188, CVE-2026-32760, CVE-2025-52903, CVE-2026-25890 | listens `0.0.0.0:80`, opt-in, root, `noauth` default | easy (official armv7 binary) | **update now** |
| 2 | Dropbear | `bin/dropbear` | 2022.83 (`-MM` fork) | 2026.94 (2026-07-23) | CVE-2026-35385 and CVE-2019-6111 (scp), CVE-2026-3706, 2026.90/.92 server fixes; CVE-2023-48795 not reachable (no chacha20) | listens :22, opt-in, root | easy | **update now** |
| 3 | OpenSSH `sftp-server` | `bin/sftp-server` | ~8.0–8.4, static | 10.6p2 | none specific to sftp-server found | via SSH only | medium | update with Dropbear |
| 4 | bftpd (+`bftpdutmp`) | `bin/bftpd`, `bin/bftpdutmp` | 3.7 (2012) | 6.7 (2026-07-08) | CVE-2020-6835, CVE-2017-16892, CVE-2020-6162, CVE-2025-11947 | listens :21, opt-in, root, anonymous | easy | **update** |
| 5 | Samba | `bin/samba/**` (12 programs), `lib/samba/**` (49 + 103 libraries) | 4.18.1 | 4.25.2 | CVE-2023-34966, -3961, -4091, -3347, -34968; CVE-2025-9640 (config-dependent) | listens :445, opt-in, root guest | hard | update when Samba is next touched |
| 6 | dnsmasq | `bin/dnsmasq` | 2.89 | 2.93 (2026-06-04) | CVE-2023-28450, CVE-2026-2291, CVE-2026-5172, CVE-2026-4893, CVE-2026-93007/-93008 | DHCP+DNS on `wlan1`, hotspot only | easy | update |
| 7 | hostapd (+`hostapd_cli`) | `bin/hostapd`, `bin/hostapd_cli` | 2.10 | 2.12.1 (2026-12-01) | 2024-1/2024-2/2026-5 do not apply to Onion's WPA-PSK config | AP on `wlan1`, hotspot only | medium | update with wpa_supplicant |
| 8 | wpa_supplicant, wpa_cli | `miyoo/app/` (outside `.tmp_update`) | 2.6 (vendor build) | 2.12.1 (2026-12-01) | KRACK set, CVE-2018-14526, w1.fi 2026-2 | always on with Wi-Fi | medium–hard | **update, carefully** |
| 9 | iw | `bin/iw` | 5.9 | 6.17 (2025-09-03) | none found | netlink only | easy | low priority |
| 10 | libnl-3, libnl-genl-3 | `lib/libnl-*.so.200` | 3.x (exact unknown) | 3.12.0 (2025-12-04) | none found | none | easy | with hostapd |
| 11 | ntpdate (NTP reference) | `bin/ntpdate` | 4.2.8p15 (built 2023-04-22) | 4.2.8p18 (2024-05-25) | CVE-2023-26551…-26554 (`mstolfp`, ntpq-side) | client, opt-in | easy | low priority |
| 12 | curl / libcurl | `bin/curl`, `lib/libcurl.so.4` | 8.1.0-DEV (`5fec927`, 2023-03-27) | 8.23.0 (2026-10-14) | 60 advisories list 8.0.1/8.1.0, e.g. CVE-2023-38545, -38039, -28319, -46218 | client, **automatic** | medium | **update + CA bundle** |
| 13 | OpenSSL 3 | `lib/libssl.so.3`, `lib/libcrypto.so.3`, `bin/openssl` | libs 3.2.0-dev (`864c70e`, 2023-03-27); CLI 3.1.0 | 4.1.1 (2026-12-01) | every 3.x advisory since 2023-03, e.g. CVE-2025-15467, CVE-2026-45447, CVE-2024-6119, CVE-2023-5363 | via curl, hostapd | medium | update with curl |
| 14 | OpenSSL 1.1.0i | `lib/libcrypto.so.1.1` | 1.1.0i (2018) | EOL branch | many | none (Parasyte Python only) | — | remove or leave to Parasyte |
| 15 | uclient-fetch (`wget`), libuclient, libubox, libustream-ssl | `bin/wget`, `lib/libuclient.so`, `lib/libubox.so`, `lib/libustream-ssl.so` | OpenWrt snapshot from a TrimUI Tina SDK (≈2017–2018) | rolling git | CVE-2019-5101, CVE-2019-5102, CVE-2020-7248 | client (OTA, scrapers) | medium | **retire** (move callers to curl) |
| 16 | mbedTLS | `lib/libmbedtls.so.10`, `libmbedx509.so.0`, `libmbedcrypto.so.0` | 2.2.1 (2015) | 4.3.0 (2026-11-16) | 81 NVD entries since 2016, e.g. CVE-2018-0487, CVE-2018-0488, CVE-2017-18187, CVE-2017-14032 | via `wget` | — | retire with #15 |
| 17 | jq | `bin/jq` | 1.6 (`1.6-dirty`, Brocky's Miyoo build) | 1.8.2 (2026-06-20) | CVE-2024-23337, CVE-2025-48060, CVE-2026-32316, CVE-2026-33947, CVE-2026-39956 | parses network JSON | easy | update |
| 18 | rsync | `bin/rsync` | 3.2.7-17-g0698ea9a | 3.5.2 (2026-11-03) | CVE-2024-12085…12088, CVE-2024-12747, the 2026 batch | client only, manual | easy | low priority |
| 19 | 7-Zip | `bin/7z` (also installer `bin/7z`) | 22.01 (2022-07-15) | 26.06 (2026-11-07) | CVE-2023-31102, CVE-2023-40481, CVE-2024-11477, CVE-2025-11001, CVE-2026-14266 | extracts downloaded OTA zips | easy | update |
| 20 | SQLite CLI | `bin/sqlite3` | 3.41.2 | 3.54.1 (2026-10-16) | CVE-2025-6965, CVE-2025-29087, CVE-2025-7458 | none | easy | low priority |
| 21 | SQLite library | `lib/libsqlite3.so*` (from root `lib/`) | 3.39.0 | 3.54.1 | as above, plus CVE-2022-46908 (CLI only) | none | easy | low priority (see sibling note) |
| 22 | FFmpeg (screen recorder) + x264 | `bin/ffmpeg`, `lib/libx264.so.155` | git `N-110759-gd815584755` (2023); x264 core 155 | FFmpeg 9.1 | many; input is the framebuffer | none | medium | low priority |
| 23 | ffplay (video player) | `bin/ffplay`, `bin/ffplay_16_9` (+ FFmpeg 2.4 libs in `lib/parasyte`) | 2.4.14 (2016) | FFmpeg 9.1 | the whole FFmpeg 2.4 tail (CVE-2016-10191/-10192 fixed in 2.4.14; later ones not) | none (local media) | medium | low priority |
| 24 | LibVNCServer + framebuffer-vncserver | `bin/vncserver`, `lib/libvncserver.so.1` | 0.9.14 | 0.9.15 (2024-12-22) | CVE-2026-32853, CVE-2026-32854 (affect ≤0.9.15) | listens :5900, opt-in, **no auth** | easy | low priority (auth is the real issue) |
| 25 | dosfstools `fsck.fat` | `bin/fsck.fat` | 4.2+git (2021-01-31) | 4.2 (2021-01-31) | none found | none | easy | none needed |
| 26 | Parasyte runtime | `bin/parasyte/*`, `lib/parasyte/**` | Python 2.7.18, FFmpeg 2.4.14 libs, libcurl 7.79.1, glibc 2.28 copy, Mesa, X11, cairo, glib … | Python 2.7 EOL 2020-01-01 | many | none, but on the global `LD_LIBRARY_PATH` | hard | leave; take off the global path |
| 27 | green (PDF reader) | `bin/green/` | unknown | unknown | — | none | medium | leave |
| 28 | poppler (+cpp, glib) | `lib/libpoppler*.so*` | 0.84.0 (2020) | 26.12.0 | many (local PDFs) | none | hard | leave |
| 29 | OpenJPEG | `lib/libopenjp2.so*` | 2.4.0 | 2.5.4 (2025-09-20) | several | none | easy | with poppler |
| 30 | Little CMS | `lib/liblcms2.so*` | 2.12 | 2.20 (2026-10-31) | several | none | easy | with poppler |
| 31 | jbig2dec | `lib/libjbig2dec.so*` | unknown | 0.20 (2023-09-14) | — | none | — | **delete** (unused) |
| 32 | gumbo | `lib/libgumbo.so*` | unknown | 0.10.1 (2015, last Google release) | — | none | — | **delete** (unused) |
| 33 | SDL_gfx | `lib/libSDL_gfx.so.15`, `lib/libSDL_rotozoom.so` | 2.0.x | 2.0.28 | none found | none | easy | leave |
| 34 | AdvanceMAME / AdvanceMENU | `bin/adv/*` | unknown, copyright 1999-2018 | v5.0 (2025-05-14) | none checked | none | medium | leave |
| 35 | ScummVM (standalone) | `bin/scummvm` | 2.7.0git (2022-10-24) | v2026.4.0 (2026-10-11) | none checked | none | medium–hard | leave |
| 36 | st (Terminal) | `bin/st` (built from submodule) | `OnionUI/app-Terminal@b8d6f98` (2023-09-03) | same repo, no newer commit | — | none | easy | leave |
| 37 | glibc pieces `libcrypt.so.1`, `libutil.so.1` | `lib/` | glibc from an OpenWrt/Linaro GCC 6.4 toolchain, version unknown | — | — | none | easy | replace with glibc 2.28's own |
| 38 | BusyBox (Onion's own build) | `bin/busybox`, applets linked into `/tmp/applets` (PR #136, not on `main`) | 1.38.0, built from source | 1.38.0 | — (it replaces Stock's 1.20.2, section 8) | keeps `telnetd`, `ftpd`, `httpd` applets | done | land #136 |
| 39 | DinguxCommander | package `App/File Explorer (DinguxCommander)/App/Commander_Italic/DinguxCommander` (built from submodule `third-party/DinguxCommander`) | `OnionUI/app-DinguxCommander@7314f86` (2022-09-03) | same repository, no newer commit | — | none | easy | leave |
| 40 | Gmu music player | `static/packages/App/Music Player (GMU)/App/Gmu/`: `gmu.bin`, 8 decoder plugins, `frontends/sdl.so`, 17 libraries | Gmu 0.10.2-RC1; libFLAC 1.3.2, libopus 1.3, libvorbis 1.3.6, libopenmpt 0.4.3, libpng 1.6.36, libjpeg-turbo 1.5.2 (`1:1.5.2-2+deb10u1`, Debian 10's package) | Gmu 0.10.1 is the newest release on the project page; `jhe2/gmu` git pushed 2026-08-02; FLAC 1.5.0, opus 1.5.2, vorbis 1.3.7, WavPack 5.9.0, libjpeg-turbo 3.2.1 | not checked (local media files) | none | medium | leave |
| 41 | PixelReader (ebook reader) | `static/packages/App/Ebook Reader (PixelReader)/App/PixelReader/`: `reader` + libxml2, libzip 1.5.2, liblzma 5.2.4, libjpeg 8, zlib 1.2.11, SDL_image | v0.6 (`9ab7e9e1`, 2023-10-18, "Update PixelReader to v0.6") | v0.6 (2023-09-10) | not checked | none | — | already latest |
| 42 | DraStic (NDS) | `static/packages/Emu/Nintendo - DS (Drastic)/Emu/NDS/`: `drastic`, `png2raw`, 10 libraries including steward-fu's SDL2 | `Version r2.5.0.4` (`10676136`, 2023-12-13) | steward-fu/nds `v1.9-rc1` (2026-12-04), with a `drastic_miyoo-mini-plus` asset | — (closed source) | none | prebuilt only | update from steward-fu's release |
| 43 | OpenBOR | `static/packages/RApp/Game engine - Open Beats of Rage/RApp/OpenBOR/OpenBOR` | "OpenBOR v4.0 Build 0 (commit hash: b00efbc), Compile Date: Apr 22 2022" | `v7533` (2024-01-01) | not checked | none | medium | leave |
| 44 | FAKE-08 (PICO-8 emulator) | `static/packages/RApp/PICO-8 (Fake8 standalone)/RApp/PICO/FAKE08` | `v0.0.2.19` | `v0.0.2.20` (tag) | — | none | easy (upstream `platform/miyoomini`) | update |
| 45 | PICO-8 runtime libraries | `static/packages/RApp/PICO-8 (PICO-8 standalone)/RApp/PICO-8/lib/`: SDL2 (Miyoo build, `dfc7375d`, 2024-05-09), `libcrypto.so.1.1` (OpenSSL 1.1.1n), expat 2.5.0, json-c, libunistring, `libneon`, `libcpt_hook`, `libEGL`; the `pico8` binary itself is the user's (`bin/` holds only `.gitkeep`) | as listed | expat 2.11.0; OpenSSL 1.1.1 is EOL | later expat and OpenSSL 1.1.1 advisories exist (not enumerated) | not checked | — | leave |
| 46 | ScummVM standalone (package) | `static/packages/RApp/SCUMM (ScummVM standalone)/RApp/scummvm/`: `scummvm` + 10 libraries | `ScummVM 2.9.0git (Dec  5 2023)` (`c7694511`) | v2026.4.0 (2026-10-11) | none checked | none | medium | with row 35 |
| 47 | GnGeo (Neo Geo) | `static/packages/RApp/SNK - Neo Geo (GnGeo)/RApp/gngeo/`: `gngeo` + SDL 1.2 | unknown (`13fc96b7`, 2023-12-17) | upstream not identified | — | none | — | leave |
| 48 | PCSX ReARMed standalone | `static/packages/RApp/Sony - PlayStation (PCSX standalone)/RApp/PCSX-ReARMed/`: `pcsx`, `pcsx-fromMiyoo`, 4 plugins, SDL 1.2 | `PCSX-ReARMed r23-98-g8987ee2` (`114109a5`, 2023-01-04) | `r26` (2026-03-29) | — | none | medium | update; replace the truncated `plugins/gpu_peops.so` ("missing section headers", `file`) |

Rows 1–37 are the first version of this note (`.tmp_update/bin`, `.tmp_update/lib`, `miyoo/app/wpa_supplicant`); rows 38–48 widen it to everything else Onion ships. Row 37 is a glibc fragment rather than a project, so the table has 48 rows and 47 third-party projects. Not counted, because they are Cores: `snes9x2005_plus_libretro.so` in the 240pSuite package and `BIOS/capsimg.so` (PUAE's IPF library, an ARMv6 Raspbian build). `xml2info` in the AdvanceMENU package belongs to row 34.

### 2.2 Onion's own programs

The 33 program directories of `src/` (the map's scope, #4), what builds them, and where each stands in the migration. A Port is the Rust replacement of one program (ADR 0005); "C" means it is still Upstream's C.

| Program(s) | Built by | Target today | Status |
|---|---|---|---|
| `axp`, `cpuclock`, `detectKey`, `pippi`, `pressMenu2Kill`, `read_uuid`, `sendUDP`, `sendkeys`, `setState`, `tree` (10) | `cargo build` from `ports/<program>/` on `integration/wave-1`; on `main` still in `Makefile:118-144` | Rust: A7 via `target-cpu=cortex-a7`, `opt-level="s"` | **Rust Port**, Wave 1, PR #83 (open, not on `main`) |
| `bootScreen`, `chargingState`, `gameSwitcher`, `mainUiBatPerc`, `playActivity`, `themeSwitcher`, `tweaks`, `packageManager`, `renameRom`, `infoPanel`, `prompt`, `batmon`, `easter`, `pngScale`, `gameNameList`, `libgamename` (`.so`, copied to `miyoo/lib`) | `Makefile:118-144` (`core`), `src/common/config.mk` | A7 flags when `PLATFORM=miyoomini` (set from `UNION_PLATFORM` by toolchain A's environment), **no `-O`: GCC's `-O0`** | C |
| `keymon` | same | A7, `-Os` | C |
| `installUI` | `Makefile:148` (installer's `bin/`) | A7, `-O0` | C |
| `batteryMonitorUI`, `playActivityUI` | `Makefile:161-164` (`apps`, into their packages) | A7, `-O0` | C |
| `clock`, `randomGamePicker` | `Makefile:166-167` | A7; `clock` `-Os -flto`, `randomGamePicker` `-O0` | C |
| `jpg2png` | not built by the `Makefile`; `bin/jpg2png` is committed | A7, `-Os` (`src/jpg2png/Makefile:2,12`); the committed binary carries the A7 attributes | C |
| SearchFilter: `filter`, `search`, `tools`, `libkbinput.so` (the copy in root `lib/` arrived with Upstream PR 1253, XK) | submodule `third-party/SearchFilter` (`OnionUI/SearchFilter@fc95ef8`, 2023-07-13), `Makefile:188-192` | **no CPU flags**, `-O3` (`src/filter/Makefile:23-25`, `src/kbinput/Makefile:23-25`), so toolchain A's default: `lib/libkbinput.so` reads VFPv3, NEON, no divide | C/C++, Onion's (OnionUI) |
| Prebuilt helpers with the A7 attributes: `jpg2png_stb`, `xcrc`, `imgpop`, `disp_init`, `freemma` | committed binaries, no recipe in the tree | A7 (read) | prebuilt |
| Prebuilt helpers without them: `readline`, root `lib/libgfx.so`, root `lib/libSDL_rotozoom.so` | committed binaries; sources in `include/gfx/gfx.c`, `include/SDL/SDL_rotozoom.c` (`ba4ba05d`, 2022-09-02) | toolchain A's default (VFPv3, NEON, no divide) | prebuilt |

So 42 of Onion's own: 33 programs (10 Rust, 23 C), SearchFilter, and 8 prebuilt helpers. `st` and DinguxCommander are built from submodules too but are forks of third-party programs (rows 36 and 39).

## 3. Build recipes

### 3.1 Shorthand used below

```sh
A7='-marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard'
OPT='-O2'      # placeholder until #120 measures each program; BusyBox measured -O2 best
RP='-Wl,-rpath=/mnt/SDCARD/.tmp_update/lib'
# $AT, an autotools build (toolchain B: CC=arm-linux-gnueabihf-gcc-8; toolchain A: CC=${CROSS_COMPILE}gcc)
CC=arm-linux-gnueabihf-gcc CXX=arm-linux-gnueabihf-g++ AR=arm-linux-gnueabihf-gcc-ar \
CFLAGS="$A7 $OPT" CXXFLAGS="$A7 $OPT" LDFLAGS="$A7 $RP" \
  ./configure --host=arm-linux-gnueabihf --prefix=/mnt/SDCARD/.tmp_update
# $CM, a CMake build
cmake -DCMAKE_SYSTEM_NAME=Linux -DCMAKE_SYSTEM_PROCESSOR=armv7l \
  -DCMAKE_C_COMPILER=arm-linux-gnueabihf-gcc -DCMAKE_CXX_COMPILER=arm-linux-gnueabihf-g++ \
  -DCMAKE_C_FLAGS="$A7 $OPT" -DCMAKE_CXX_FLAGS="$A7 $OPT" -DCMAKE_EXE_LINKER_FLAGS="$A7" \
  -DCMAKE_INSTALL_RPATH=/mnt/SDCARD/.tmp_update/lib
```

The BusyBox recipe is the worked example of all this (**read**, `integration/busybox-1:third-party/busybox/`): toolchain B; the tarball's sha256 checked on every run (`build-busybox.sh:50-57`); `SOURCE_DATE_EPOCH` pinned for byte-for-byte rebuilds (`:58-63`); `cc-wrapper` stands in for `CC` and appends `ONION_FLAGS` last so the A7 flags and the `-O` level win over the project's own, and logs every compile and link line (`cc-wrapper:5-9,28-33`); `make -C "$obj" -j6 CROSS_COMPILE=arm-linux-gnueabihf- CC=/tmp/gcc AR=arm-linux-gnueabihf-gcc-ar-8` (`build-busybox.sh:268-270`), where `/tmp/gcc` is `ONION_CC=arm-linux-gnueabihf-gcc-8 exec cc-wrapper` (`:327-329`); `-O2` without BusyBox's `-Os` size tuning (`size-tuning.txt`); dynamic against glibc 2.28; then `check-busybox.sh` verifies the six attributes, `NEEDED libc.so.6` and the glibc ceiling, and a qemu battery compares behaviour with Stock's 1.20.2. "Toolchain B + `cc-wrapper`" below means that pattern. Toolchain A is needed only for programs that link the Miyoo SDL 1.2 or `libmi_*` from its sysroot; it is amd64-only, so on the development Mac it runs emulated and slowly.

### 3.2 Official upstream binaries checked against the target

| Binary (downloaded 2026-12-04) | What it is | Meets the target? |
|---|---|---|
| File Browser v2.63.23 `linux-armv7-filebrowser.tar.gz` | static Go 1.26.5, `CGO_ENABLED=0 GOARCH=arm GOARM=7`, no ARM attributes | **yes** (Go's `GOARM=7` is hard-float VFP; Go does not use NEON for general code: inference); needs a Go rule in #120's check |
| jq 1.8.2 `jq-linux-armhf` | static, `GCC: (Ubuntu 13.3.0-6ubuntu2~24.04.1)`, `Tag_FP_arch: VFPv3-D16`, `NEONv1`, no `Tag_DIV_use`; jq's CI builds it `--enable-static --enable-all-static CFLAGS="-O2 -pthread -fstack-protector-all"` | **no**: runs, but misses VFPv4 and divide; rebuild |
| 7-Zip 26.06 `7z2606-linux-arm.tar.xz` (`7zz` dynamic, `7zzs` static) | Arm GNU 9.2-2019.12, `Tag_FP_arch: FP for ARMv8`, `NEON for ARMv8`, newest `GLIBC_2.16`, no versioned `GLIBCXX` | **no** as attributed: the ARMv8 attributes come from runtime-dispatched AES/SHA code (`C/AesOpt.c:679`), so it most likely runs (inference), but #120's check would reject it; rebuild with the A7 flags and an exemption for those functions, or disable them |

All three read with toolchain B's `readelf -A/-V/-d` and `strings`; the source of the last line is `7z2606-src.tar.xz` (`CPP/var_gcc_arm.mak`, `CPP/7zip/7zip_gcc.mak:28-33`).

### 3.3 Third-party components: recipe and verdict

"Today" is how the shipped file came to be. Verdicts: **yes** (the standard recipe, then the usual device test), **caveats** (a named obstacle), **no**, or **latest** (nothing newer). "Deps on device" says whether what it links is already on the card.

| # | Component | Today | Latest, source | Build system | Parameters for the target | Deps on device | Pitfalls with glibc 2.28 / GCC 8 | To latest |
|---|---|---|---|---|---|---|---|---|
| 1 | File Browser | prebuilt, Go 1.21.0, static, no ARM attributes | v2.63.23, `github.com/filebrowser/filebrowser` | Go (`go.mod`: `go 1.25.0`) + goreleaser | ship the official `linux-armv7` binary, or `CGO_ENABLED=0 GOOS=linux GOARCH=arm GOARM=7 go build -trimpath -ldflags="-s -w"` with Go ≥ 1.25 | none (static) | none; #120 needs a Go rule | **caveats**: `filebrowser.db` migration from 2.26 and the `config set` flags Onion uses (section 7.1) need a device test |
| 2 | Dropbear | prebuilt `-MM` fork, Arm GNU 8.3, A7 attributes; source gone | 2026.94, `github.com/mkj/dropbear` | autoconf | toolchain B + `cc-wrapper`; `$AT`; Onion's paths (host keys in `/mnt/SDCARD/.tmp_update/etc/dropbear/`, `SFTPSERVER_PATH`) in `localoptions.h` (`INSTALL.md:5`); drop `ssh-dss`, group1 and CBC there; `make PROGRAMS="dropbear dropbearkey"` | libcrypt (device glibc); libutil missing on device: static `-lutil` or ship glibc 2.28's | none known | **caveats**: the `-MM` behaviour (blank-password root with `-B`, the login `PATH`/`LD_LIBRARY_PATH`) has to be rebuilt from the old binary's strings |
| 3 | OpenSSH `sftp-server` | prebuilt static, Debian 10.2.1, A7 attributes | V_10_6_P2, `github.com/openssh/openssh-portable` | autoconf | `$AT --without-openssl`, `make sftp-server`; static acceptable (no NSS) | none | whether 10.6 still builds without zlib was not checked | **yes** |
| 4 | bftpd | prebuilt, Arm GNU 8.3, VFPv3 default | 6.7, SourceForge `bftpd` | configure + make | `$AT`; `make` | libcrypt (device) | none known | **yes** |
| 5 | Samba | prebuilt 4.18.1 (A7 attributes); its libraries are named `…cpython-37m-x86-64-linux-gnu…` although ARM, so the last build used the host's Python naming | 4.25.2, `git.samba.org` | waf (Python 3 on the build host) | `./configure --cross-compile --cross-answers=<file>` (or `--cross-execute='qemu-arm-static -L <sysroot>'`), file server only: `--without-ad-dc --without-ldap --without-ads --without-pam --disable-cups`; `CC`/`CFLAGS` with `$A7` | MIT Kerberos, GnuTLS ≥ 3.6.13 (glibc 2.28 has `getrandom`, so not 3.7.2: `wscript_configure_system_gnutls:6-10`), nettle, gmp, talloc/tevent/tdb/ldb: all to be built and shipped | the cross-answers file; the dependency tree | **caveats**: largest build in the list |
| 6 | dnsmasq | prebuilt, VFPv3 default | 2.93, `thekelleys.org.uk` | plain make | `make CC=arm-linux-gnueabihf-gcc CFLAGS="$A7 $OPT" LDFLAGS="$A7"`; options through `COPTS` (`src/config.h`) | none | none known | **yes** |
| 7 | hostapd, `hostapd_cli` | prebuilt 2.10, VFPv3 default | 2.12.1, `w1.fi` | make + `.config` | `cd hostapd; cp defconfig .config`, set `CONFIG_LIBNL32=y`, `CONFIG_TLS=openssl`; `make CC=… CFLAGS="$A7 $OPT -I<libnl>/include/libnl3" LDFLAGS="$A7 $RP"` | libnl-3 (row 10), OpenSSL (row 13): shipped | builds with rows 10 and 13 | **yes** |
| 8 | wpa_supplicant, `wpa_cli` | vendor prebuilt 2.6, OpenWrt GCC 6.4, against Stock's `libnl-tiny.so`, VFPv3 | 2.12.1, `w1.fi` | make + `.config` | as row 7 in `wpa_supplicant/`, with `CONFIG_DRIVER_NL80211=y`, `CONFIG_CTRL_IFACE=y`, `CONFIG_WPS=y` (the WPS script uses it), libnl-3 or `CONFIG_LIBNL_TINY=y` against `miyoo/lib/libnl-tiny.so` | libnl-tiny is in `miyoo/lib`; libnl-3 and OpenSSL shipped | none known for the compiler | **caveats**: must keep Stock's `8188fu` driver, MainUI's `wpa_cli` calls and `/appconfigs/wpa_supplicant.conf` working; device test of every Wi-Fi screen |
| 9 | iw | prebuilt 5.9, VFPv3 default, links OpenSSL | 6.17, `kernel.org` | plain make + pkg-config | `make CC=… CFLAGS="$A7 $OPT" LDFLAGS="$A7 $RP" PKG_CONFIG_PATH=<libnl prefix>` | libnl-3 shipped | none known | **yes** |
| 10 | libnl-3, libnl-genl-3 | prebuilt, version unknown, VFPv3 default | 3.12.0, `github.com/thom311/libnl` | autotools | `$AT --disable-cli`; keep SONAME `.so.200` | — | none known | **yes** |
| 11 | ntpdate | prebuilt 4.2.8p15, A7 attributes | 4.2.8p18, `ntp.org` | autotools | `$AT --without-crypto`, build `ntpdate/` only; NTP's configure cannot probe `yielding select` when cross-compiling and wants it answered (`--with-yielding-select=yes`; claim from common cross-build practice, not verified here) | none | — | **yes** (or use BusyBox 1.38's `ntpd -q` once #136 lands) |
| 12 | curl, libcurl | prebuilt 8.1.0-DEV, Debian 8.3, VFPv3-D16 | 8.23.0, `curl.se` | autotools or CMake | `$AT --with-openssl=<prefix> --with-ca-bundle=/mnt/SDCARD/.tmp_update/etc/ssl/cacert.pem --without-libpsl --without-nghttp2 --disable-ldap`; keep SONAME `libcurl.so.4` | OpenSSL shipped; zlib in `miyoo/lib` (1.2.8/1.2.11) | current curl refuses to configure without libpsl unless told `--without-libpsl` (curl's configure; inference from curl 8.x behaviour, not run) | **yes** |
| 13 | OpenSSL 3 | prebuilt 3.2.0-dev snapshot, VFPv3 default | 4.1.1 (`openssl-library.org`), whose `VERSION.dat` has `SHLIB_VERSION=4`; 3.5.10 LTS keeps `.so.3` | Perl `Configure` | `./Configure linux-armv4 --cross-compile-prefix=arm-linux-gnueabihf- --prefix=… --openssldir=… shared no-tests $A7 $OPT` | — | needs only a C99 compiler (`INSTALL.md:54`) | **caveats**: 4.x renames the libraries to `libssl.so.4`/`libcrypto.so.4`, so curl, hostapd, `hostapd_cli`, iw and `bin/openssl` must be rebuilt in the same change; 3.5 LTS is the drop-in |
| 14 | OpenSSL 1.1.0i | prebuilt, OpenWrt GCC 6.4 | EOL | — | — | — | — | **no**: remove or leave to Parasyte |
| 15 | uclient-fetch (`wget`), libuclient, libubox, libustream-ssl | prebuilt TrimUI SDK builds | rolling OpenWrt git | — | — | — | — | **no**: retire; BusyBox 1.38's `wget` (row 38) has HTTPS (section 7.15) |
| 16 | mbedTLS 2.2.1 | prebuilt | 4.3.0 | — | — | — | — | **no**: retire with row 15 |
| 17 | jq | prebuilt `1.6-dirty` (Brocky), VFPv3 default | 1.8.2, `github.com/jqlang/jq` | autotools, bundled oniguruma | toolchain B + `cc-wrapper`; `$AT --with-oniguruma=builtin --disable-docs` (dynamic), or jq's own `--enable-static --enable-all-static` with `$A7` | none | the official `jq-linux-armhf` misses the target (section 3.2) | **yes** (rebuild) |
| 18 | rsync | prebuilt 3.2.7, VFPv3 default | 3.5.2, `rsync.samba.org` | autotools | `$AT --disable-openssl --disable-xxhash --disable-zstd --disable-lz4 --disable-md2man` | none | none known | **yes** |
| 19 | 7-Zip | prebuilt 22.01 (Arm GNU 9.2), attributed "FP for ARMv8" | 26.06, `github.com/ip7z/7zip` | GNU make | in `CPP/7zip/Bundles/Alone2`: `make -f ../../cmpl_gcc_arm.mak` with `var_gcc_arm.mak` set to `CROSS_COMPILE=arm-linux-gnueabihf-`, `MY_ARCH=$A7` (upstream's line is `-mtune=cortex-a53 -march=armv7-a`) | `libstdc++.so.6` (device 6.0.25) | `7zip_gcc.mak:28` builds with `-Werror -Wall -Wextra`, which GCC 8 may trip (not tried); the ARMv8 per-function code (section 3.2) | **caveats**; the installer's copy (`Makefile:155`) follows |
| 20 | SQLite CLI | prebuilt 3.41.2, A7 attributes | 3.54.1, `sqlite.org` | amalgamation | `arm-linux-gnueabihf-gcc $A7 $OPT shell.c sqlite3.c -ldl -lpthread -lm` or `$AT` on the autoconf tarball | none | none known | **yes** |
| 21 | SQLite library | 3.39.0, built by toolchain A's `/root/setup-sqlite.sh` from `sqlite-autoconf-3390000`, VFPv3 default | 3.54.1 | amalgamation | as row 20, `-shared -fPIC`, SONAME `libsqlite3.so.0` | — | Rust Ports bundle their own SQLite (`rusqlite` `bundled`, `integration/wave-1:Cargo.toml:29`) | **yes** |
| 22 | FFmpeg (recorder), x264 | prebuilt git `N-110759`, A7 attributes; x264 core 155, VFPv3 default | FFmpeg 9.1 (`n9.1`), x264 stable | FFmpeg `configure`; x264 `configure` | `./configure --enable-cross-compile --cross-prefix=arm-linux-gnueabihf- --arch=arm --cpu=cortex-a7 --target-os=linux --enable-neon --extra-cflags="$A7" --extra-ldflags="$A7 $RP" --disable-everything` + the encoders, muxers and `fbdev` input Tweaks' recorder uses; x264 `--host=arm-linux-gnueabihf --cross-prefix=arm-linux-gnueabihf- --enable-shared --extra-cflags="$A7"` | x264 shipped | FFmpeg needs C11 (`configure:5954`): GCC 8 has it | **caveats**: the component set must be read off the recorder's command line and tested |
| 23 | ffplay (video player) | prebuilt 2.4.14 against Parasyte's FFmpeg 2.4 libraries | FFmpeg 9.1 | FFmpeg `configure` | as row 22 with `--enable-ffplay` | needs SDL2: only the Miyoo SDL2 forks bundled by rows 42/45 | current `ffplay` is an SDL2 program (inference), and upstream SDL2 has no Miyoo Mini video backend (inference from rows 42/45 shipping steward-fu's fork) | **caveats** |
| 24 | LibVNCServer + framebuffer-vncserver | prebuilt 0.9.14 (A7 attributes) / server VFPv3 default | 0.9.15 | CMake | `$CM -DWITH_OPENSSL=OFF -DWITH_GNUTLS=OFF -DWITH_SDL=OFF -DWITH_GTK=OFF`; framebuffer-vncserver with `$CM` | none | none known | **yes** |
| 25 | dosfstools `fsck.fat` | prebuilt 4.2+git, A7 attributes | 4.2 | autotools | `$AT` | none | — | **latest** |
| 26 | Parasyte runtime | third-party bundle (Python 2.7.18, glibc copy, Mesa …) | EOL | — | — | — | — | **no**: not Onion's to rebuild; scope its `LD_LIBRARY_PATH` instead |
| 27 | green (PDF reader) | prebuilt, A7 attributes | upstream not identified | — | — | — | — | **no** (no source) |
| 28 | poppler (+cpp, glib) | prebuilt 0.84.0, A7 attributes | 26.12.0, `gitlab.freedesktop.org/poppler` | CMake | `$CM` with a newer compiler | cairo, glib, fontconfig, freetype, OpenJPEG, lcms2, libtiff, libjpeg, libpng, curl: mostly from Parasyte today | **requires CMake ≥ 3.28 and C++23** (`CMakeLists.txt:1,51`): GCC 8 cannot; a GCC ≥ 11 cross compiler against the glibc 2.28 sysroot with `-static-libstdc++` could (inference) | **caveats** (new toolchain) |
| 29 | OpenJPEG | prebuilt 2.4.0, A7 attributes | 2.5.4 | CMake | `$CM -DBUILD_CODEC=OFF` | — | none known | **yes** |
| 30 | Little CMS | prebuilt 2.12, A7 attributes | 2.20 | autotools / meson | `$AT` | — | none known | **yes** |
| 31 | jbig2dec | prebuilt, unused | 0.20 | — | — | — | — | **no**: delete |
| 32 | gumbo | prebuilt, unused | 0.10.1 | — | — | — | — | **no**: delete |
| 33 | SDL_gfx | prebuilt 2.0.x, VFPv3-D16 | 2.0.28 | autotools | toolchain A (Miyoo SDL 1.2 in its sysroot); `$AT --disable-mmx` | SDL 1.2 (device) | none known | **yes** |
| 34 | AdvanceMAME / AdvanceMENU (+ `xml2info`) | prebuilt, Debian 8.3, VFPv3-D16; **`bin/adv/advd2` is an x86-64 ELF** | v5.0, `github.com/amadvance/advancemame` | autotools | toolchain A; `$AT` with the SDL 1.2 of its sysroot | SDL 1.2 (device) | not tried | **caveats**: Onion's patches (if any) are unknown; delete `advd2` now |
| 35 + 46 | ScummVM (`bin/scummvm` 2.7.0git and the package's 2.9.0git) | prebuilt; `bin/scummvm` VFPv3 default, the package A7 | v2026.4.0, `github.com/scummvm/scummvm` | ScummVM `configure` | toolchain A; `./configure --host=miyoomini --enable-release`: upstream's `miyoomini` host already adds `-marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -O3 -march=armv7ve -ffast-math` and finds SDL through the sysroot's `sdl-config` (`configure:1910-1914,4041-4053`) | SDL 1.2 (device) + the package's 10 libraries | C++11 is the floor (`configure:2408`) | **caveats**: large build under emulation; ship one copy, not two |
| 36 | st (Terminal) | built from submodule, `-Os` + A7 (`config.mk:17`) | no newer commit | plain make | as is (toolchain A) | SDL 1.2 | — | **latest** |
| 37 | `libcrypt.so.1`, `libutil.so.1` | prebuilt, OpenWrt GCC 6.4 | glibc 2.28's own | — | copy from toolchain B's `/usr/arm-linux-gnueabihf/lib` | — | — | **yes** |
| 38 | BusyBox | built from source, toolchain B, `-O2`, A7 | 1.38.0 | kconfig + make | section 3.1 | glibc 2.28 | — | **yes** (PR #136) |
| 39 | DinguxCommander | built from submodule, `-Os` + A7 (`Makefile:13`) | no newer commit | plain make | as is (toolchain A, `sdl-config` from the sysroot) | SDL 1.2 family | — | **latest** |
| 40 | Gmu + decoders | prebuilt; `gmu.bin` and `sdl.so` A7, the decoders and the 17 libraries Debian 10 builds (14 VFPv3-D16, 3 with NEON) | Gmu 0.10.1 release / `jhe2/gmu` git; decoder libraries as in row 40 of section 2.1 | plain make + per-decoder libraries | toolchain A for `gmu.bin`; each library `$AT`/`$CM` | SDL 1.2 (device) | many small builds | **caveats**: the shipped 0.10.2-RC1 is newer than the last release; git master would have to be tested |
| 41 | PixelReader | prebuilt v0.6, A7 attributes | v0.6 | — | — | — | — | **latest** |
| 42 | DraStic | prebuilt r2.5.0.4 (Ubuntu/Linaro 5.4.1; VFPv4, NEON, no divide attribute) + steward-fu SDL2 | steward-fu/nds `v1.9-rc1`, `drastic_miyoo-mini-plus` zip | closed source | download only; check its attributes and glibc with section 1.4 | its own libraries | — | **caveats**: prebuilt only, exempt from #120 like Stock's closed libraries |
| 43 | OpenBOR | prebuilt v4.0 (2022), A7 | `v7533` | make (`engine/`) | toolchain A, SDL2 needed (inference) | SDL2: Miyoo fork | no Miyoo Mini target found upstream (inference) | **caveats** |
| 44 | FAKE-08 | prebuilt v0.0.2.19, Debian 8.3, A7, `GLIBCXX_3.4.21` | v0.0.2.20 | make (`platform/miyoomini/Makefile`) | upstream's `miyoomini` Makefile already uses the A7 flags and `-Ofast`, `TOOLCHAIN := union` = toolchain A (`platform/miyoomini/Makefile:14-40`) | SDL 1.2 | — | **yes** |
| 45 | PICO-8 runtime libraries | prebuilt for the user's closed `pico8` | — | — | — | — | — | **no**: they serve a closed binary; leave |
| 47 | GnGeo | prebuilt, A7 | not identified | — | — | — | — | **no** |
| 48 | PCSX ReARMed standalone | prebuilt r23-98 (A7 for `pcsx-fromMiyoo`, VFPv3 default for `pcsx`) | `r26`, `github.com/notaz/pcsx_rearmed` | own `configure` + make | `CC=… CFLAGS="$A7 $OPT" ./configure --platform=generic` plus NEON GPU; **not** `--platform=miyoo`, which is the ARM926 Miyoo (`configure:142-147`, `optimize_arm926ej`) | SDL 1.2 | the shipped `pcsx` comes from an unknown Miyoo Mini fork | **caveats** |

Tally over the 48 rows (35 and 46 share a recipe row but are two components): **yes** 19 (rows 3, 4, 6, 7, 9, 10, 11, 12, 17, 18, 20, 21, 24, 29, 30, 33, 37, 38, 44); **caveats** 16 (1, 2, 5, 8, 13, 19, 22, 23, 28, 34, 35, 40, 42, 43, 46, 48); **no** 9 (14, 15, 16, 26, 27, 31, 32, 45, 47); **latest** 4 (25, 36, 39, 41).

### 3.4 Onion's own programs

| Group | Recipe | Change #120 asks for |
|---|---|---|
| Rust Ports (10, PR #83) | section 1.1, Rust rows | none for the CPU (A7 already); measure `opt-level="s"` against `2`/`3` on the device |
| C built by the `Makefile` (22 + `jpg2png`) | toolchain A, `src/common/config.mk:54` | add an explicit `-O` level per program, measured; read the flags from the Device Target file |
| SearchFilter | toolchain A, its own `Makefile` | add the A7 flags (today none) |
| `libgfx.so`, `libSDL_rotozoom.so`, `readline` | committed binaries | rebuild from `include/gfx/gfx.c`, `include/SDL/SDL_rotozoom.c` with the A7 flags; `readline`'s source (`linenoise.c` embedded) is not in the tree |
| `jpg2png_stb`, `xcrc`, `imgpop`, `disp_init`, `freemma` | committed binaries with A7 attributes | none for the CPU; no recipe in the tree, so no `-O` change possible without their sources |

## 4. Build plan

In the order of the ranking (section 5), one line per ticket-sized piece. Effort: **S** a download or one small autotools build, **M** a build with dependencies or a device test of a Wi-Fi or SSH path, **L** a dependency tree or a new toolchain. Every build line uses toolchain B with `cc-wrapper` and `check-*.sh` as BusyBox does unless it says toolchain A, carries `$A7` on compile and link lines, an explicit `-O` level (placeholder `-O2` until measured, #120), and passes section 1.4's checks before it reaches the card.

| Order | Component | Latest | Build method | Parameters | Effort |
|---|---|---|---|---|---|
| 0 | Device Target file and CI check (#120) | — | one file read by `config.mk`, `.cargo/config.toml`, the Core image, Open MainUI | `$A7`; Rust `target-cpu=cortex-a7`; Go rule `GOARM=7`; exemptions: Stock's closed libraries, DraStic, PICO-8's libraries, 7-Zip's dispatched AES/SHA | M |
| 1 | File Browser | v2.63.23 | official `linux-armv7` binary (or `go build`) | `CGO_ENABLED=0 GOOS=linux GOARCH=arm GOARM=7`; test `filebrowser.db` and `config set` | S |
| 2 | Dropbear + `sftp-server` | 2026.94 + V_10_6_P2 | autoconf | `$AT`, `localoptions.h` with Onion's paths, no `ssh-dss`/group1/CBC; `sftp-server` `--without-openssl`; static `-lutil` or glibc 2.28's `libutil.so.1` | M |
| 3a | OpenSSL | 3.5.10 LTS (drop-in `.so.3`) or 4.1.1 (`.so.4`, rebuild consumers) | Perl `Configure` | `linux-armv4 --cross-compile-prefix=arm-linux-gnueabihf- shared no-tests $A7 $OPT` | M |
| 3b | curl + CA bundle | 8.23.0 | autotools | `--with-openssl --with-ca-bundle=… --without-libpsl --without-nghttp2 --disable-ldap`; remove `-k`, `--no-check-certificate`, `curl \| sh` | M |
| 3c | Retire uclient-fetch, libubox, libustream-ssl, mbedTLS, OpenSSL 1.1.0i | — | delete; callers to curl or BusyBox `wget` | — | S |
| 4 | bftpd | 6.7 | configure + make | `$AT` | S |
| 5 | libnl → iw → hostapd → wpa_supplicant | 3.12.0, 6.17, 2.12.1, 2.12.1 | autotools / make + `.config` | `CONFIG_DRIVER_NL80211`, `CONFIG_LIBNL32` (or `CONFIG_LIBNL_TINY`), `CONFIG_CTRL_IFACE`, `CONFIG_WPS`, `CONFIG_TLS=openssl`; device test of MainUI Wi-Fi, WPS, hotspot | L |
| 6 | Samba | 4.25.2 | waf | `--cross-compile --cross-answers`, file server only; GnuTLS ≥ 3.6.13, Kerberos, nettle, gmp | L |
| 7 | jq | 1.8.2 | autotools | `--with-oniguruma=builtin --disable-docs` | S |
| 8 | dnsmasq | 2.93 | make | `CC`, `CFLAGS`, `COPTS` | S |
| 9 | 7-Zip (system and installer copies) | 26.06 | GNU make | `cmpl_gcc_arm.mak`, `var_gcc_arm.mak` with `MY_ARCH=$A7`; decide on the ARMv8 AES/SHA functions | M |
| 10 | LibVNCServer + framebuffer-vncserver | 0.9.15 | CMake | `$CM`, no OpenSSL/GnuTLS/SDL | S |
| 11 | ntpdate (or drop it for BusyBox `ntpd -q`) | 4.2.8p18 | autotools | `--without-crypto`, `--with-yielding-select=yes` | S |
| 12 | rsync | 3.5.2 | autotools | no openssl/xxhash/zstd/lz4 | S |
| 13 | SQLite CLI + library | 3.54.1 | amalgamation | SONAME `libsqlite3.so.0` | S |
| 14 | `libcrypt.so.1`, `libutil.so.1` | glibc 2.28 | copy | from toolchain B | S |
| 15 | FFmpeg recorder + x264 | 9.1 | FFmpeg `configure` | `--arch=arm --cpu=cortex-a7 --enable-neon --disable-everything` + the recorder's components | M |
| 16 | OpenJPEG, lcms2, SDL_gfx | 2.5.4, 2.20, 2.0.28 | CMake / autotools | `$CM` / `$AT` (SDL_gfx in toolchain A) | S |
| 17 | FAKE-08 | v0.0.2.20 | upstream `platform/miyoomini` | toolchain A, as upstream | S |
| 18 | PCSX ReARMed standalone | r26 | own `configure` | `--platform=generic`, `$A7`; replace the truncated `gpu_peops.so` | M |
| 19 | DraStic | steward-fu `v1.9-rc1` | download | check attributes/glibc; exempt | S |
| 20 | ScummVM (one copy) | v2026.4.0 | `configure --host=miyoomini` | toolchain A | L |
| 21 | AdvanceMAME/MENU | v5.0 | autotools | toolchain A; delete `advd2` now | M |
| 22 | Gmu, OpenBOR, ffplay | git / v7533 / 9.1 | various | Miyoo SDL 1.2/SDL2 forks | L |
| 23 | poppler stack | 26.12.0 | CMake | needs GCC ≥ 11 + `-static-libstdc++` against glibc 2.28: a third toolchain | L |
| — | Deletions at no build cost | — | — | `libjbig2dec.so*`, `libgumbo.so*`, `bin/adv/advd2`, `miyoo/lib/libwifi_api.so`; scope `lib/parasyte` off the global `LD_LIBRARY_PATH` | S |
| — | Onion's own | — | section 3.4 | explicit `-O` per C program; A7 flags for SearchFilter; rebuild `libgfx.so`, `libSDL_rotozoom.so` | M |

Not planned: Parasyte, green, GnGeo, PICO-8's libraries (no source, closed, or not Onion's); PixelReader, `st`, DinguxCommander and `fsck.fat` are already at their latest.

Issue #3's no-interleaving rule applies (**read**, #3 amendment of 2026-12-01): RetroArch and the tools Onion's scripts call (curl, jq, 7-Zip, sqlite3, wget, BusyBox …) are not to change while a Port of a program that calls them is under Parity; the standalone apps and emulators of `static/packages` are not called by any Port (**inference**), like the Cores.

## 5. Ranking

Exposure was scored from section 7.0: automatic network use (curl/OTA, wpa_supplicant) > opt-in LAN listener as root without auth by default (File Browser, Dropbear, bftpd, Samba, VNC, Telnet) > hotspot-only (dnsmasq, hostapd) > network data parsed by a local tool (jq, 7-Zip) > local files only. Staleness is years behind plus the count and severity of applicable CVEs. Effort is the "Build" column. The ranking in the summary follows; the reasoning behind the less obvious places:

- **File Browser above Dropbear**: both are root listeners, but File Browser's no-auth mode needs no password at all, it has many more applicable advisories, and its update is a download.
- **The TLS path ranks third, not first**, although it is the only automatic one, because its CVEs are mostly unreachable for plain GETs; its value is in fixing the configuration (CA bundle, no `-k`, no `curl | sh`), which is cheap once the library update is done.
- **wpa_supplicant fifth**: highest exposure by default (adjacent attacker, always on with Wi-Fi), but medium–hard effort and a device test that must cover MainUI's Wi-Fi screens and WPS.
- **Samba sixth**: real, reachable CVEs, but opt-in and the hardest build in the list.
- **VNC tenth**: a library update does not change that it has no authentication.
- **Telnet** is Stock BusyBox's `telnetd` and is not in the ranking: it is replaced by #136 (row 38), not updated separately.
- **The packages of rows 39–48** are local-media apps and emulators with no listener; they sit below rank 11 whatever their age.

## 6. Method

1. Listed `static/build/.tmp_update/{bin,lib}`, `static/build/miyoo/{app,lib}`, `static/dist`, `static/packages/{App,Emu,RApp}`, `static/configs/.tmp_update`, root `lib/` (copied into `.tmp_update/lib` by `Makefile:73` and the installer), `.gitmodules` and the `Makefile` targets that build or copy binaries (`Makefile:118-148` for Onion's C and the installer, `161-167` for the apps, `175-197` for RetroArch and the submodules). Every git-tracked file under `static/` and `lib/` that starts with `\x7fELF`, outside `static/build/RetroArch/`, was scanned: 557 files.
2. Ran, in toolchain B (`onion-cores-build`, Debian 10, `arm-linux-gnueabihf-readelf`), with the repository mounted read-only and the script fed on stdin, over each of the 557: `readelf -A` (CPU, FP, SIMD, divide, VFP-args tags), `readelf -V` (newest `GLIBC_`/`GLIBCXX_`), `readelf -d` (NEEDED), `readelf -l` (interpreter), `readelf -p .comment`. Classes: 211 VFPv4 + NEON-FMA + divide and 183 VFPv4 + NEON + divide (394, the A7 set), 105 VFPv3 + NEON without divide (toolchain A's default), 39 VFPv3-D16 without NEON (Debian's default), 11 VFPv4 + NEON without divide, 2 ARMv6, 1 VFPv2 (`8188fu.ko`), 1 ARMv8-attributed (`bin/7z`), 1 VFPv4 + NEON-FMA without divide, and 3 with no ARM attributes (`bin/filebrowser`, Go; `bin/adv/advd2`, x86-64; `gpu_peops.so`, truncated).
3. Opened both toolchain images with `docker run` and read: compiler banner and `-v` configure line, `-Q --help=target` defaults, the sysroot's `lib`, `usr/lib`, `usr/include` and `pkgconfig`, `linux/version.h`, and toolchain A's `/root/setup-env.sh`.
4. Built one throwaway Rust program in the derived image (section 1.3) and read its attributes; nothing of it was kept.
5. Downloaded File Browser v2.63.23 `linux-armv7`, jq 1.8.2 `jq-linux-armhf`, 7-Zip 26.06 `linux-arm` and its source into fresh empty directories of the session's scratch area, extracted them there, and read them with toolchain B's `readelf` (files streamed in with `tar`); nothing downloaded was executed.
6. Read version strings with `strings -a`, and File Browser's Go build info. Took provenance from `git log --follow` per file and the commit messages and Upstream PRs they cite (`gh pr view`).
7. Took latest versions from GitHub releases/tags (`gh api`), `git ls-remote --tags` on the projects' own repositories, and the projects' download pages (ntp.org, sqlite.org, kernel.org, SourceForge for bftpd, w1.fi/releases, Gmu's project page). Build requirements from the files at the release tag: FFmpeg `configure`, poppler `CMakeLists.txt`, ScummVM `configure`, OpenSSL `INSTALL.md` and `VERSION.dat`, Samba `wscript_configure_system_gnutls`, Dropbear `INSTALL.md`, jq's CI workflow, File Browser's `go.mod` and `.goreleaser.yml`, FAKE-08's `platform/miyoomini/Makefile`, PCSX ReARMed's `configure`, SearchFilter's, DinguxCommander's and app-Terminal's makefiles.
8. Took CVEs from the projects' own security pages where they exist (curl `https://curl.se/docs/vuln.json`, `https://openssl-library.org/news/vulnerabilities/`, `https://www.samba.org/samba/history/security.html` and the per-CVE announcements, `https://w1.fi/security/`, `https://www.sqlite.org/cves.html`, `https://www.ntp.org/support/securitynotice/`, `https://ffmpeg.org/security.html`, `https://www.openssh.com/security.html`, Dropbear's `CHANGES`), GitHub's advisory database (`gh api /advisories?affects=github.com/filebrowser/filebrowser/v2`), the Go vulnerability database (`https://vuln.go.dev/ID/GO-…json`), and otherwise NVD's API (`https://services.nvd.nist.gov/rest/json/cves/2.0?keywordSearch=…`). CVEs were not looked up for rows 39–48.
9. Network exposure: read `runtime.sh`, `script/network/update_networking.sh`, `script/ota_update.sh`, the scraper and netplay scripts, `src/tweaks/network.h`, the default config files in `static/configs/.tmp_update/config/`, and Onion's own user docs in `website/docs/07-apps/03-network-features/`.

## 7. Components in detail

The evidence behind rows 1–37 of section 2.1, kept from the first version of this note; section 7.37 covers rows 38–48.

### 7.0 How the network services are switched on

| Fact | Kind | Source |
|---|---|---|
| Each service is a flag file `.tmp_update/config/.<name>State`; `flag_enabled` is `[ -f "$sysdir/config/.$flag" ]` | read | `update_networking.sh:710-713` |
| The defaults shipped in `static/configs/.tmp_update/config/` contain no `.sshState`, `.ftpState`, `.httpState`, `.smbdState`, `.telnetState`, `.ntpState` or `.auth*State`; Tweaks reads them with `config_flag_get` | read | `ls -la static/configs/.tmp_update/config/`; `src/tweaks/network.h:58-69` |
| So every service, and the clock sync, is **off by default** and **without authentication** the first time it is switched on | inference from the two rows above | — |
| At every networking check, `check` starts each service whose flag is set, provided Wi-Fi is on | read | `update_networking.sh:76-84` |
| `/etc/passwd` is bind-mounted from `config/passwd` at boot; `root`'s hash `qdGt8T0XjiWXI` is DES-crypt of the empty string and `onion`'s `a8wphFnlBn9kM` is DES-crypt of `onion` | read | `runtime.sh:30-32`; `static/configs/.tmp_update/config/passwd`; checked with `perl -e 'print crypt("", "qd")'` |
| Onion's docs give `onion`/`onion` for SSH, FTP and Samba, `admin`/`admin` for File Browser with auth on, and say that with SSH auth off "you can connect with the username `root` and no password"; Telnet has no authentication; VNC "there is no password and no encryption" | claim | `website/docs/07-apps/03-network-features/03-ssh-sftp.md:48-49,88`, `01-samba-file-sharing.md:35`, `02-http-file-server.md:47`, `05-telnet.md:41`, `07-vnc-server.md:61` |
| Whenever Wi-Fi is up and no update was checked this boot, `ota_update.sh check` runs in the background; it calls `curl -k -s https://api.github.com/repos/$GITHUB_REPOSITORY/releases/…` | read | `update_networking.sh:107-112`; `ota_update.sh:14,23-31,116-118` |
| A manual OTA run executes `curl -k -s https://raw.githubusercontent.com/$GITHUB_REPOSITORY/main/static/build/.tmp_update/script/ota_bootstrap.sh \| sh` and downloads the release with `wget --no-check-certificate` | read | `ota_update.sh:101-103,191` |
| With the clock toggle on, time comes from `curl -s http://worldtimeapi.org/api/ip.txt` (plain HTTP), then `curl -k` to `timeapi.io` and `api.ipify.org`, then `ntpdate -t 3 -u time.google.com` | read | `update_networking.sh:531-571` |
| The scrapers call `curl -k` and `wget --no-check-certificate` or plain `http://` | read | `scraper/menu.sh:65`, `scrap_screenscraper.sh:110,510`, `scrap_launchbox.sh:318`, `scrap_retroarch.sh:164-168` |
| Upstream PR 1958 (2026-10-30, open) proposes "Use curl instead of wget for OTA updates" and adds a `cacert.pem` | read | `research/upstream-state:docs/research/upstream-state.md:129` |

### 7.1 File Browser

| Fact | Kind | Source |
|---|---|---|
| `bin/filebrowser` is a 14.8 MB static ARM ELF built with `go1.21.0`, main module `command-line-arguments`, `github.com/filebrowser/filebrowser/v2 (devel)` | read | Go build info; `readelf` |
| Updated "to version 2.26 from version 2.23" in `14b4be9f` (Upstream PR 1309, 2023-12-11), linking `https://github.com/filebrowser/filebrowser/releases/tag/v2.26.0` (published 2023-11-02) | claim (version); read (commit) | `git log`; `gh api repos/filebrowser/filebrowser/releases/tags/v2.26.0` |
| Started as `filebrowser -p 80 -a 0.0.0.0 -r /mnt/SDCARD -d config/filebrowser/filebrowser.db`; with auth off the method is `noauth` | read | `update_networking.sh:352-392` |
| Latest: v2.63.23 (2026-07-27); upstream publishes `linux-armv7-filebrowser.tar.gz` | read | `gh api repos/filebrowser/filebrowser/releases/latest` |
| GitHub lists 45 advisories for the module; the ranges of 42 include 2.26.0, among them CVE-2026-29188 (critical, TUS delete bypasses permission, < 2.61.1), CVE-2026-32760 (critical, signup grants admin, < 2.62.0), CVE-2026-54088 (critical, pre-auth command injection via auth hook, < 2.63.6), GHSA-6jqf-mv7m-3q7p (critical, request smuggling via dependency, < 2.45.2), CVE-2025-52903/-52904/-52995 (command execution, < 2.33.10), CVE-2026-25890 (path-based ACL bypass, < 2.57.1) | read | `gh api /advisories?affects=github.com/filebrowser/filebrowser/v2` |
| Go 1.21.0's `net/http` has CVE-2023-39325 (fixed 1.21.3) and CVE-2023-45288 (fixed 1.21.9), both HTTP/2 | read | `https://vuln.go.dev/ID/GO-2023-2102.json`, `GO-2024-2687.json` |

**Reachability (inference).** In `noauth` mode every visitor on the LAN is the admin user, with full read/write over `/mnt/SDCARD` as root; most advisories are about privilege boundaries between File Browser users, which `noauth` does not have, so they matter when the user turns auth on. The Go HTTP/2 issues do not apply: File Browser serves plain HTTP here, and Go negotiates HTTP/2 only over TLS by default. The hook and command-runner advisories (CVE-2026-54088, CVE-2025-52903) are the ones that turn a File Browser account into a shell. **Build: easy**: use the upstream `linux-armv7` release; check that `config set --branding.*` and `--auth.method=noauth|json` (`runtime.sh:72-77`, `update_networking.sh:385-389`) still work on the existing `filebrowser.db`.

### 7.2 Dropbear

| Fact | Kind | Source |
|---|---|---|
| `bin/dropbear` identifies as `SSH-2.0-dropbear_2022.83-MM`, built with Arm GNU 8.3-2019.03, needs `libutil.so.1`, `libcrypt.so.1`, `GLIBC_2.28` | read | `strings`, `readelf` |
| Onion paths are compiled in: host keys in `/mnt/SDCARD/.tmp_update/etc/dropbear/`, `sftp-server` at `/mnt/SDCARD/.tmp_update/bin/sftp-server`, and a login `PATH`/`LD_LIBRARY_PATH` that includes `.tmp_update/lib/parasyte` | read | `strings` |
| Added in `285dce19` (Upstream PR 1189, 2023-10-17): "built from dropbear 2022.83 (current one is built on 2017.75)… Source and build instructions can be found [here](https://github.com/tGecko/dropbear)" | claim | `gh pr view 1189 --repo OnionUI/Onion` |
| `github.com/tGecko/dropbear` returns 404 today; the earlier 2017.75 build came from `anzz1/dropbear-embedded` branch `miyoomini` (last push 2023-06-02) | read | `gh api repos/tGecko/dropbear`; `gh api repos/anzz1/dropbear-embedded/branches` |
| Run as `dropbear -R -B` (auth off: blank passwords accepted, so `root` logs in with none) or `dropbear -R` | read | `update_networking.sh:287,302-312` |
| Offers `diffie-hellman-group1-sha1`, `ssh-dss`, `hmac-sha1`, `aes128-cbc` besides modern algorithms; no `chacha20-poly1305` string | read | `strings` |
| Latest: 2026.94 (2026-07-23) | read | `gh api repos/mkj/dropbear/releases`; `CHANGES` at `DROPBEAR_2026.94` |
| Security fixes since 2022.83 per `CHANGES`: 2024.84 adds Strict KEX against CVE-2023-48795 (Terrapin; Dropbear says only chacha20-poly1305 is affected); 2025.88 fixes CVE-2025-47203 (dbclient only); 2025.89 fixes CVE-2025-14282 (affects 2024.84–2025.88, not 2022.83); 2026.90 fixes forced-command bypass with `-t`, non-blocking `authorized_keys`, scp CVE-2019-6111 and CVE-2026-35385, an out-of-bounds `close()`; 2026.92 forbids `-B` with `-t` and fixes long `authorized_keys` lines; 2026.93 fixes an X11-forwarding use-after-free (X11 not built by default); NVD also lists CVE-2026-3706 (curve25519 range check, "up to 2025.89") | read | `dropbear_CHANGES` lines 1-300, 396-455; NVD |

**Reachability (inference).** Terrapin (CVE-2023-48795) needs chacha20-poly1305 in Dropbear's own words, and this build has no such string, so it most likely does not apply; the scp and `authorized_keys` fixes apply only if the user uses scp or keys. The weak algorithms and the blank-password root login are configuration, not CVEs, and a rebuild is the moment to drop them. **Build: easy** (autoconf, bundled libtomcrypt); the Onion-specific paths go in `localoptions.h`, and the `-MM` changes have to be reconstructed from the binary's strings because the source is gone.

### 7.3 OpenSSH `sftp-server`

| Fact | Kind | Source |
|---|---|---|
| Static ARM ELF, `GCC: (Debian 10.2.1-6) 10.2.1 20210110`, no version string | read | `readelf`, `strings` |
| Its extensions are `posix-rename`, `statvfs`/`fstatvfs`, `hardlink`, `fsync`, `lsetstat` and not `limits@openssh.com`; in `openssh-portable` `lsetstat` first appears at `V_8_0_P1` and `limits` at `V_8_5_P1` | read | `strings`; `sftp-server.c` at tags `V_7_9_P1`…`V_8_8_P1` via `gh api` |
| So it is OpenSSH 8.0–8.4; Debian 11's GCC 10.2.1 points at Debian 11's OpenSSH 8.4p1 | inference | — |
| Added in `59d2a85c` (2023-06-01): "sft-server bin that allows SFTP connections with the master password" | claim | commit message |
| Latest: `V_10_6_P2` | read | `git ls-remote` |
| OpenSSH's security page lists no sftp-server issue after 7.6 | read | `https://www.openssh.com/security.html` |

Not a listener on its own; Dropbear runs it after login. **Build: medium** (static build of one program from openssh-portable without OpenSSL). Rebuild it together with Dropbear.

### 7.4 bftpd

| Fact | Kind | Source |
|---|---|---|
| `bin/bftpd` prints `Bftpd version %s` with the adjacent string `3.7`; built with Arm GNU 8.3 in `/opt/miyoomini-toolchain` | read | `strings -a -n 3` (lines 597-598) |
| bftpd 3.7 was published 2012-02-20; latest 6.7, 2026-07-08 | read | `https://sourceforge.net/projects/bftpd/files/bftpd/` |
| Added in `eaa9bd68` (2023-03-20, "Ftp server in pacman packages"); `bftpdutmp` since `ba4ba05d` (2022-09-02) | read | `git log` |
| No-auth config: user `anonymous`→`ftp`, `ANONYMOUS_USER="yes"`, "Any password fits", STOR/DELE/MKD/RMD allowed, chroot `/mnt/SDCARD/`; auth config: `onion` only, `root` denied | read | `static/configs/.tmp_update/config/bftpd.conf`, `bftpdauth.conf` |
| Also started by the Pokémon netplay scripts over the hotspot | read | shell inventory note, `research/shell-inventory:docs/research/shell-inventory.md:151-156` |
| CVEs affecting 3.7 by their stated ranges: CVE-2017-16892 (memory leak in rename, < 4.7), CVE-2020-6835 (heap off-by-one in transfer error checking, < 5.4, CVSS 9.8), CVE-2020-6162 (out-of-bounds read, reported on 5.3), CVE-2025-11947 (`expand_groups`, up to 6.2, local config) | read | NVD keyword search `bftpd` |

**Build: easy** (configure + make; needs only `libcrypt`). Exposure: opt-in, plaintext, root, anonymous write.

### 7.5 Samba

| Fact | Kind | Source |
|---|---|---|
| `smbd`, `smbpasswd`, ten `libexec/samba/rpcd_*`/`samba-*` daemons, and 152 libraries (49 in `lib/samba`, 103 in `lib/samba/private`); every library exports symbols versioned `SAMBA_4.18.1_SAMBA4` | read | `strings`, `ls` |
| Bundled dependencies include MIT Kerberos (`libkrb5.so.3`, `libgssapi_krb5.so.2`), GnuTLS 3.6.x (newest symbol version `GNUTLS_3_6_14`), nettle (`NETTLE_8`), gmp, jansson, ncurses | read | `strings` |
| Added in `67fc5a66` (Upstream PR 973, 2023-07-10) | read | `git log` |
| Started by `start_smbd.sh` with the Onion password set for user `onion`; `smb.conf` has `guest account = root`, `server role = standalone server`, shares `public = 1`, `writable = 1`, `valid users = onion`; no `check password script`, no printers | read | `script/network/start_smbd.sh`, `static/configs/.tmp_update/config/smb.conf` |
| Latest: `samba-4.25.2` | read | `git ls-remote https://git.samba.org/samba.git` |
| Samba advisories after 4.18.1: 2023-07 (CVE-2022-2127, CVE-2023-3347, CVE-2023-34966, CVE-2023-34967, CVE-2023-34968; fixed 4.18.5), 2023-10 (CVE-2023-3961, CVE-2023-4091, CVE-2023-4154, CVE-2023-42669, CVE-2023-42670; fixed 4.18.8), 2025-10 (CVE-2025-10230, CVE-2025-9640), 2026-05 (CVE-2026-4408, CVE-2026-4480, CVE-2026-2340, CVE-2026-3012, CVE-2026-3238, CVE-2026-1933), 2026-07 (CVE-2026-6949, -58216, -58218, -58221, -58222, -58224), 2026-10 (CVE-2026-109411), 2026-11 (CVE-2026-120377) | read | `https://www.samba.org/samba/history/security.html` and each `security/CVE-….html` |

**Reachability (inference, from each announcement's subject and Onion's `smb.conf`).** Apply: CVE-2023-34966 (Spotlight `mdssvc` infinite loop; Onion ships `rpcd_mdssvc`), CVE-2023-34968 (Spotlight path disclosure), CVE-2023-3961 (pipe names reach Unix sockets), CVE-2023-4091 (truncate through a read-only open), CVE-2023-3347 (SMB2 signing). Do not apply: the AD DC, KDC, DNS, WINS, CTDB, WORM, Ceph and GPO issues; the two 2026 unauthenticated RCEs (CVE-2026-4408 needs a `check password script` with `%u`; CVE-2026-4480 needs a print command with `%J`); CVE-2025-9640 only with `vfs_streams_xattr`. CVE-2026-1933 (reparse points) was not assessed. **Build: hard**: waf cross-compiling needs a cross-answers file, and the dependency tree (Kerberos, GnuTLS, nettle, gmp, talloc/tevent/tdb/ldb) is large; a minimal file-server-only configuration helps.

### 7.6 dnsmasq and 7.7 hostapd (netplay hotspot)

| Fact | Kind | Source |
|---|---|---|
| `bin/dnsmasq` is `dnsmasq-2.89`; `bin/hostapd`/`hostapd_cli` are v2.10 ("Copyright (c) 2004-2022"), linked to `libnl-3`, `libnl-genl-3`, `libssl.so.3`, `libcrypto.so.3` | read | `strings`, `readelf` |
| Both added in `d937d44f` (2023-05-29); `hostapd_cli` in `a75d37a4` (2023-07-18) | read | `git log` |
| They run only for the hotspot, on `wlan1`: `dnsmasq --conf-file=config/dnsmasq.conf -u root` (DHCP 192.168.100.101–200, `no-resolv`, DNS port not disabled), `hostapd -i wlan1 config/hostapd.conf` (`wpa=2`, `WPA-PSK`, fixed passphrase `onionos+`, no SAE, no RADIUS) | read | `update_networking.sh:415-416`, `static/configs/.tmp_update/config/dnsmasq.conf`, `hostapd.conf` |
| Latest: dnsmasq 2.93 (2026-06-04); hostapd 2.12.1 (2026-12-01) | read | `https://thekelleys.org.uk/dnsmasq/`, `git ls-remote`; `https://w1.fi/releases/` |
| dnsmasq CVEs after 2.89 in NVD: CVE-2023-28450 (EDNS size, fixed 2.90), CVE-2023-49441, CVE-2026-2291 (`extract_name` heap overflow), CVE-2026-5172, CVE-2026-4890/-4891 (DNSSEC), CVE-2026-4892 (DHCPv6), CVE-2026-4893, CVE-2026-6507 (BOOTREPLY), CVE-2026-12725, CVE-2026-12969, CVE-2026-93006…-93011, CVE-2026-133730 (DHCPv6 relay) | read | NVD keyword search `dnsmasq` (filtered to dnsmasq itself) |
| w1.fi advisories after hostapd 2.10: 2024-1 (RADIUS, CVE-2024-3596), 2024-2 (SAE H2E groups), 2026-1 (multi-link, v2.11+), 2026-5 (RADIUS Message-Authenticator) | read | `https://w1.fi/security/` |

**Reachability (inference).** None of hostapd's advisories applies to a WPA-PSK, RADIUS-free, SAE-free config. dnsmasq's DNS-parsing CVEs need a DNS reply from upstream, and `no-resolv` with no `server=` leaves it with no upstream; its DHCPv4 code is reachable by any hotspot client. **Build: dnsmasq easy (no dependencies); hostapd medium** (libnl and OpenSSL first).

### 7.8 wpa_supplicant and wpa_cli (`miyoo/app`, outside `.tmp_update`)

| Fact | Kind | Source |
|---|---|---|
| `static/build/miyoo/app/wpa_supplicant` is `wpa_supplicant v2.6`, built with `OpenWrt/Linaro GCC 6.4-2017.11`, linked to Stock's `libnl-tiny.so`; WPS strings present, no SAE or P2P strings | read | `strings`, `readelf` |
| Added in `176c80a1` (2023-03-01, "binaries / libs changes as in Shmurtz's demo SD") | read | `git log` |
| Onion starts it at Wi-Fi-on (`script/redirect/wpa_supplicant:6`); MainUI and the WPS script drive it through `wpa_cli` | read | that script; `research/wifi-and-libraries:docs/research/wifi-saved-networks.md:22-23,67` |
| Latest: 2.12.1 (2026-12-01) | read | `https://w1.fi/releases/` |
| Advisories reaching 2.6: 2017-1 KRACK (CVE-2017-13077, -13078, -13079, -13080, -13081, -13086, -13087, -13088), 2018-1 (CVE-2018-14526, "All wpa_supplicant versions"), 2026-2 ("All versions of wpa_supplicant"); 2019-x, 2022-1, 2024-2, 2026-3 need SAE; 2020-2, 2021-1 need P2P; 2026-4 needs mesh | read | `https://w1.fi/security/` and each advisory's text |

Whether the vendor patched KRACK into this 2.6 cannot be told from the binary (**unknown**). **Build: medium–hard (inference)**: the build itself is ordinary, but the result must keep working with Stock's `8188fu` driver over nl80211, MainUI's `wpa_cli` calls and `/appconfigs/wpa_supplicant.conf`, and it needs a device test.

### 7.9 iw and 7.10 libnl

`bin/iw` prints `iw version %s` with `5.9` stored nearby (**read**, `strings -n 2`); latest 6.17 (2025-09-03, kernel.org directory listing). `libnl-3.so.200`/`libnl-genl-3.so.200` carry no version string; latest libnl is 3.12.0 (2025-12-04, GitHub release). Both arrived in `d937d44f`; both are local netlink tools with no CVE found in NVD for this use. **Build: easy.** `iw` also links `libssl.so.3`/`libcrypto.so.3` (**read**, `readelf`), so it follows OpenSSL's SONAME.

### 7.11 ntpdate

| Fact | Kind | Source |
|---|---|---|
| `ntpdate 4.2.8p15@1.3728 Sat Apr 22 21:36:32 UTC 2023` | read | `strings` |
| Added in `087eedc6` (Upstream PR 853, 2023-06-01) because `ntpd` advanced time by an hour | claim | commit message |
| Latest 4.2.8p18 (2024-05-25); p16 fixed NTP bugs 3806–3808 and 3767, p17 and p18 "No security fixes" | read | `https://www.ntp.org/downloads/`, `https://www.ntp.org/support/securitynotice/` |
| NVD: CVE-2023-26551…-26554 are `mstolfp` out-of-bounds writes in libntp, "may be able to attack a client ntpq process"; CVE-2023-26555 is `praecis_parse` in a refclock driver | read | NVD |

Not reachable through `ntpdate` as far as the descriptions go (inference). **Build: easy** (but the NTP tree is large); BusyBox 1.38's `ntpd -q` is an alternative once #136 lands.

### 7.12 curl and 7.13 OpenSSL 3

| Fact | Kind | Source |
|---|---|---|
| `bin/curl` and `lib/libcurl.so.4` are `8.1.0-DEV`, built with Debian 8.3.0 cross GCC; commit message: "Freshly compiled curl 8.1.0-DEV (5fec927)… with support of freshly compiled openssl (864c70e)" | read; claim | `strings`; `b5595686` (2023-03-28) |
| `5fec927` is curl master of 2023-03-27; `864c70e` is OpenSSL master of 2023-03-27 | read | `gh api repos/curl/curl/commits/5fec927`, `gh api repos/openssl/openssl/commits/864c70e` |
| `libcrypto.so.3` says `OpenSSL 3.2.0-dev`; `libssl.so.3`'s newest symbol version is `OPENSSL_3.0.3`; `bin/openssl` (added `17dc7e98`, 2023-06-14) says `OpenSSL 3.1.0 14 Mar 2023` | read | `strings` |
| libcurl needs `libssl.so.3`, `libcrypto.so.3`, `libz.so.1` (resolved from `miyoo/lib`, zlib 1.2.8), no nghttp2, no libssh | read | `readelf -d`; `cmp miyoo/lib/libz.so.1 miyoo/lib/libz.so.1.2.8` |
| Users of OpenSSL 3: curl, hostapd, hostapd_cli, iw, `openssl` (scraper credential decoding, `scrap_screenscraper.sh:280-281`); users of libcurl: curl, poppler | read | `readelf -d` over `static/build` |
| Latest: curl 8.23.0 (2026-10-14); OpenSSL 4.1.1 (2026-12-01) | read | GitHub releases |
| curl's `vuln.json` lists 60 vulnerabilities whose affected versions include 8.0.1 or 8.1.0. Four were fixed in 8.1.0 (CVE-2023-28319…-28322, published 2023-05-17, so most likely after `5fec927`: inference); the rest include CVE-2023-38545 (SOCKS5 heap overflow, High), CVE-2023-38039 (headers eat memory), CVE-2023-38546, CVE-2023-46218, CVE-2024-2004, CVE-2024-7264, CVE-2024-11053, CVE-2025-0725 and the 2025–2026 batches | read | `https://curl.se/docs/vuln.json` |
| OpenSSL advisories since 2023-03-27 that list a 3.1.0 or 3.0.x range, e.g. CVE-2023-2650, CVE-2023-5363, CVE-2024-6119, CVE-2024-5535, CVE-2025-9230, CVE-2025-15467 (High, CMS stack overflow), CVE-2026-45447 (High, `PKCS7_verify` use-after-free), CVE-2026-84782 (High, DTLS); the 2026 advisories list fixes only for the 3.0, 3.4, 3.5, 3.6, 4.0 and 4.1 lines | read | `https://openssl-library.org/news/vulnerabilities/` |

**Reachability (inference).** curl is used for plain GETs to fixed hosts without a proxy, so SOCKS5, HTTP/2, SSH, LDAP, netrc and cookie issues do not apply; response-handling bugs (CVE-2023-38039) do, from any host or from anyone in the path, because `-k` disables verification. Most OpenSSL advisories are in CMS/PKCS7/CMP/DTLS code that a TLS client doing GET does not reach. The larger problem is the missing certificate check. **Build: medium**: OpenSSL `Configure linux-armv4` plus curl's autoconf; keep the SONAMEs `libssl.so.3`/`libcrypto.so.3`/`libcurl.so.4` so hostapd, iw and poppler keep loading; ship a CA bundle and set `CURL_CA_BUNDLE` or `--cacert`.

### 7.14 OpenSSL 1.1.0i

`lib/libcrypto.so.1.1` is `OpenSSL 1.1.0i 14 Aug 2018`, built with `OpenWrt/Linaro GCC 6.4-2017.11`, added in `176c80a1` (**read**). The only ELF files that need it are Parasyte's Python modules `_ssl.so` and `_hashlib.so`, which also need `libssl.so.1.1`, which is not on the card (**read**, `readelf -d`). So `_ssl` cannot load and only `_hashlib` might use it (**inference**). Recommendation: leave it to the Parasyte bundle or remove it after checking Parasyte's ports.

### 7.15 uclient-fetch (`wget`) and 7.16 mbedTLS

| Fact | Kind | Source |
|---|---|---|
| `bin/wget` is OpenWrt's `uclient-fetch` (strings `uclient-fetch`, `Usage: %s [options] <URL>`), needing `libuclient.so` and `libubox.so`; `libustream-ssl.so` (loaded by libuclient for HTTPS) needs mbedTLS | read | `strings`, `readelf -d` |
| `libustream-ssl.so` carries the build path `/home/alfchen/ProjectData/trimui_allwinner/s3_r333_tina_3.5.1/…/compile_dir/target/ustre…`; the mbedTLS libraries carry the same SDK's toolchain path and say `mbed TLS 2.2.1` | read | `strings` |
| So these are a Miyoo engineer's OpenWrt-based TrimUI (Allwinner Tina) SDK builds, not Stock firmware files and not built by Onion | inference from the paths | — |
| Added in `5088ed45` ("Adding wget with ssl support", 2023-03-27) | read | `git log` |
| Callers: OTA download, scrapers, `util_netcheck.sh`, always with `--no-check-certificate` or `http://` | read | section 7.0 |
| Latest Mbed TLS: 4.3.0 (2026-11-16); uclient/ustream-ssl/libubox are rolling OpenWrt git with no releases | read | GitHub releases |
| NVD: CVE-2019-5101/-5102 (ustream-ssl information leak), CVE-2020-7248 (libubox blob JSON stack overflow); for mbedTLS, 81 entries since 2016, including CVE-2018-0487 and CVE-2018-0488 (RCE, before 2.7.0/2.1.10), CVE-2017-18187, CVE-2017-14032, CVE-2017-2784 | read | NVD |

**Recommendation (inference).** Rebuilding this OpenWrt stack only to keep a second HTTPS client is poor value: curl already does the job. Move the `wget` callers to curl (Upstream PR 1958 does this for OTA), then delete `bin/wget` and the five libraries. ADR 0006 on `integration/busybox-1` keeps Onion's `wget` ahead of BusyBox's applet, so after deletion `wget` would resolve to BusyBox 1.38's applet. That build has HTTPS: `busybox.config` sets `CONFIG_WGET=y`, `CONFIG_FEATURE_WGET_HTTPS=y`, `CONFIG_FEATURE_WGET_OPENSSL=y` and `CONFIG_TLS=y` (**read**, `integration/busybox-1:third-party/busybox/busybox.config:1003-1018`). BusyBox's own help text says the applet first runs `openssl s_client`, which verifies certificates by default unless `--no-check-certificate` is passed, and falls back to its internal TLS when `openssl` cannot be executed, and that the internal TLS does not verify certificates (**read**, `networking/wget.c:95-130` of the 1.38.0 tarball; `networking/tls.c:1505`, "Since we do not verify cert validity"). Onion ships `bin/openssl`, so the verifying path would be taken (**inference**); the callers' `--no-check-certificate` would still turn it off.

### 7.17 jq

`bin/jq` says `1.6-dirty`; added in `c027a59c` (2023-04-04) with "credits Brocky / low_k0, https://github.com/Brocky/jq-miyoo-mini/" (**read**; the repo's latest release is `jq-1.6+miyoo-mini0.1.1`, 2022-07-22). Latest jq 1.8.2 (2026-06-20), with an official `jq-linux-armhf` asset (**read**, GitHub). NVD entries whose stated range includes 1.6: CVE-2024-23337 (≤ 1.7.1), CVE-2025-48060 (≤ 1.7.1, found by fuzzing), CVE-2026-32316 (≤ 1.8.1), CVE-2026-33947 (≤ 1.8.1), CVE-2026-39956 (< 1.8.2), CVE-2025-9403 (`jq_test.c`, ≤ 1.6, test code only); the decNumber ones (CVE-2023-50246, CVE-2023-50268, CVE-2024-53427) are 1.7+ only. jq parses JSON from `api.github.com`, `timeapi.io` and Screenscraper, all over `curl -k`. **Build: easy**. The official `jq-linux-armhf` asset is static and built without VFPv4 or divide (section 3.2), so rebuild rather than ship it.

### 7.18 rsync

`bin/rsync` says `v3.2.7-17-g0698ea9a`, "no openssl-crypto", added `99a24024` (2023-03-28, "Credits: tuff") (**read**). No Onion script calls it (**read**, `grep -r rsync static/build/.tmp_update/script static/packages`), so it runs only when someone uses it over SSH. Latest 3.5.2 (2026-11-03). NVD: CVE-2024-12084…12088 and CVE-2024-12747 (Jan 2025), CVE-2025-10158, and the 2026 batches (CVE-2026-43617…43620, CVE-2026-53783…53803, CVE-2026-70452…70464, CVE-2026-119741). Client-side ones (malicious server) apply if the user syncs from an untrusted server. **Build: easy.**

### 7.19 7-Zip

`bin/7z` says `7-Zip (z) 22.01 (armt) : Copyright (c) 1999-2022 Igor Pavlov : 2022-07-15`, built with Arm GNU 9.2-2019.12, dynamic (`GLIBC_2.16`, `libstdc++.so.6`) (**read**). The installer copies it into its own `bin/` (`Makefile:155`). Latest 26.06 (2026-11-07), with an official `7z2606-linux-arm.tar.xz` (**read**). NVD: CVE-2023-31102 (Ppmd7, < 23.00), CVE-2023-40481 (SquashFS write), CVE-2023-52168/-52169 (NTFS, < 24.01), CVE-2024-11477 (Zstd, < 24.07), CVE-2025-53816/-53817 (< 25.00), CVE-2025-55188 (symlinks, < 25.01), CVE-2025-11001/-11002 (ZIP traversal), CVE-2026-14266 (XZ heap overflow), CVE-2026-48092…48112, CVE-2026-104086, CVE-2026-125742. Inputs: OTA zips and themes, downloaded without certificate checks. **Build: easy–medium**: the official `linux-arm` build needs no versioned `GLIBCXX` but is attributed "FP for ARMv8" because of runtime-dispatched AES/SHA code (section 3.2); a rebuild with the A7 flags still has to decide on those functions. The shipped 22.01 is attributed the same way (**read**, `readelf -A`).

### 7.20–7.21 SQLite

`bin/sqlite3` is 3.41.2 (`2023-03-22 11:56:21 0d1fc92f…`), added `5cbe5052` (2023-10-17) (**read**). `lib/libsqlite3.so*` is 3.39.0, covered in `research/wifi-and-libraries:docs/research/sdl-sqlite-on-the-card.md` §1. Latest 3.54.1 (2026-10-16) (**read**, `https://www.sqlite.org/chronology.html`). sqlite.org's CVE page lists, among others, CVE-2025-7458 (fixed 3.42.0), CVE-2025-29087 (3.49.1), CVE-2025-6965 (3.50.2), CVE-2025-7709 (3.50.3) and ten 2026 CVEs fixed in 3.54.0; all need attacker-controlled SQL or database files. Local only. **Build: easy** (amalgamation).

### 7.22 FFmpeg (screen recorder) and x264

`bin/ffmpeg` says `FFmpeg version N-110759-gd815584755` (a 2023 git build), needs `libx264.so.155` (x264 core 155) (**read**). Added `d414814d` (Upstream PR 1299, 2023-12-14) for Tweaks' screen recorder (**read**). Input is the framebuffer, not network or user files (**inference**). Latest FFmpeg 9.1 (tag `n9.1`). **Build: medium.** Low priority.

### 7.23 ffplay and FFmpeg 2.4.14

`bin/ffplay` and `ffplay_16_9` say `version 2.4.14` and need FFmpeg 2.4 libraries (`libavcodec.so.56` …) that exist only in `lib/parasyte` (`FFmpeg version 2.4.14`) (**read**). Used by the "Video Player (FFplay)" app and MAME 2003-Plus launcher (**read**, `static/packages`). FFmpeg's security page lists 2.4.14 as the last 2.4 release (fixing CVE-2016-10191, CVE-2016-10192, CVE-2016-6164 and others); every later FFmpeg fix is missing (**read**, `https://ffmpeg.org/security.html`). Input: video files on the card. **Build: medium** (it would also need its own libraries instead of Parasyte's). Low priority.

### 7.24 LibVNCServer and framebuffer-vncserver

`lib/libvncserver.so.1` says `LibVNCServer 0.9.14`; `bin/vncserver` is built from `/root/workspace/framebuffer-vncserver/src/framebuffer-vncserver.c` ("default is 5900") (**read**). Started from Tweaks as `vncserver -k /dev/input/event0 -F <fps> -r 180` (`src/tweaks/network.h:385`), so a VNC client gets the screen and can inject input (**read**; inference for "inject"). Added `24792bfe` (Upstream PR 1206, 2023-12-14). Latest 0.9.15 (2024-12-22); NVD lists CVE-2026-32853/-32854 for "0.9.15 and prior", and CVE-2020-25708 for 0.9.12 (**read**). Upstream framebuffer-vncserver has no tags. **Build: easy** (CMake). The lack of authentication is the exposure; it is documented by Onion as intended.

### 7.25 dosfstools `fsck.fat`

`fsck.fat 4.2+git (2021-01-31)`, added `14e1c487` (2023-06-15) for the OTA disk check (**read**). Latest release is still 4.2 (2021-01-31) (**read**). Nothing to do.

### 7.26 Parasyte runtime

| Fact | Kind | Source |
|---|---|---|
| `lib/parasyte/` holds 77 entries: a glibc 2.28 copy (`libc.so.6`, "GNU C Library (GNU Toolchain for the A-profile Architecture 8.2-2018-08) … 2.28", plus `ld-linux-armhf.so.3`, `libm`, `libpthread`, `libdl`), Python 2.7.18 (`libpython2.7.so.1.0`, `python2.7/`), FFmpeg 2.4.14 libraries, `libcurl.so.4` 7.79.1, Mesa/EGL/GLES, X11/xcb, glib/gio, cairo, pixman, fontconfig, `libpng16`, `libjpeg.so.9`, `libtiff.so.5`, `libwebp.so.7`, `libx264.so.152`, SDL 1.2 and SDL2 | read | `ls`, `strings` |
| `bin/parasyte/python*` are 5 KB launchers | read | `ls -la` |
| Added in `7e2fab58` ("V4.1 beta with ports", 2023-03-13) | read | `git log` |
| `runtime.sh:4` (and `blue_light.sh:3`, `disp_csc_reset.sh:4`, `init_env.sh:3`) put `$sysdir/lib/parasyte` last in the global `LD_LIBRARY_PATH` | read | those lines |
| So any program whose library is not found earlier loads Parasyte's copy: poppler (`green`) gets `libpng16`, `libjpeg.so.9`, `libtiff.so.5` from there | read (`readelf -d` of `libpoppler.so.94`) + inference (resolution order) | — |
| Python 2.7 support "officially stopped January 1 2020"; 2.7.18 is the last release | read | `https://peps.python.org/pep-0373/` |

This is a third-party ports runtime, not something Onion maintains; updating it is out of Onion's hands (**inference**). The actionable item is the global `LD_LIBRARY_PATH` entry: scoping it to the programs that need it would stop Parasyte's 2016–2021 libraries from being picked up by unrelated programs. Which ports and programs depend on that global entry was not checked (open question).

### 7.27–7.32 PDF stack, SDL_gfx

| Fact | Kind | Source |
|---|---|---|
| `bin/green/green` says "green - the PDF reader" and needs `libpoppler-glib.so.8`, glib, cairo, SDL 1.2 | read | `strings`, `readelf -d` |
| `libpoppler.so.94` says `0.84.0`; `libopenjp2.so.2.4.0` and `liblcms2.so.2.0.12` by file name (OpenJPEG 2.4.0, lcms 2.12) | read | `strings`, `ls` |
| `libjbig2dec.so*` and `libgumbo.so*` are needed by no ELF file in `static/build` and no file in `static/packages` mentions them | read | `readelf -d` scan; `grep -rl -a libgumbo.so static` |
| Latest: poppler 26.12.0, OpenJPEG 2.5.4 (2025-09-20), lcms2 2.20 (2026-10-31), jbig2dec 0.20 (2023-09-14), gumbo 0.10.1 (2015, Google's last), SDL_gfx 2.0.28 | read | `git ls-remote` (poppler, SDL_gfx), GitHub releases |
| `lib/libSDL_gfx.so.15` is SDL_gfx 2.0.x (`SDL_gfxBlitRGBA`), used by `imgpop` and GMU; root `lib/libSDL_rotozoom.so` is built from `SDL_rotozoom.c` and used by many of Onion's own programs | read | `strings`, `readelf -d`, `src/*/Makefile` |

All local-file parsers with no network input (**inference**). Poppler is "hard" to rebuild because current poppler is a C++ project with a large dependency tree (cairo, glib, fontconfig, freetype, OpenJPEG, lcms, libtiff, libjpeg, libpng, curl) and its C++ must fit `GLIBCXX_3.4.25` or be linked statically (**inference**; poppler's compiler requirement was not checked). jbig2dec and gumbo can be deleted.

### 7.33 AdvanceMAME / AdvanceMENU and 7.34 ScummVM

`bin/adv/advmame` says "AdvanceMAME - Copyright (C) 1999-2018 by Andrea Mazzoleni", built with Debian 8.3.0 cross GCC; the exact version is not in the binary (**read**). Latest v5.0 (2025-05-14). `bin/scummvm` says `ScummVM 2.7.0git (Oct 24 2022 20:37:46)` (**read**); latest v2026.4.0 (2026-10-11). Both are emulators reading local game files; no CVEs were looked up. Not recommended for updating on security grounds. Two more facts (**read**, `file`, `strings`): `bin/adv/advd2` is an x86-64 ELF (`/lib64/ld-linux-x86-64.so.2`), added with AdvanceMENU in `ca739635` (2023-03-28), so it cannot run on the device; and the ScummVM standalone package (row 46) carries a second, newer ScummVM, `2.9.0git (Dec  5 2023)`, next to `bin/scummvm`'s 2.7.0git. Upstream ScummVM has a `miyoomini` host in its `configure` (section 3.3).

### 7.35 st (Terminal)

Built from the submodule `third-party/Terminal` = `OnionUI/app-Terminal` at `b8d6f98` (2023-09-03), a fork of `Shourai/st`, itself "st - simple terminal … Modified to run on RS-97" (**read**, `.gitmodules`, `git submodule status`, `gh api repos/OnionUI/app-Terminal`). `Makefile:194-195` copies `st` into `.tmp_update/bin`. Onion-maintained fork; nothing upstream to follow.

### 7.36 `libcrypt.so.1` and `libutil.so.1`

Both are glibc libraries built with `OpenWrt/Linaro GCC 6.4-2017.11` (same TrimUI SDK toolchain as #15), added in `176c80a1` (**read**). `/lib` comes first in `LD_LIBRARY_PATH`, so the device's own `libcrypt-2.28.so` wins over the shipped `libcrypt.so.1`; Stock has no `libutil`, so Dropbear and Parasyte's Python load the shipped `libutil.so.1`, which carries `GLIBC_PRIVATE` references from a different glibc build (**read** for the facts; **inference** for the resolution). That it works today is shown by SSH working; replacing it with glibc 2.28's own `libutil` (from the Debian 10 image) removes the mismatch at no cost (**inference**).

### 7.37 The packages, submodules and BusyBox (rows 38–48)

| Fact | Kind | Source |
|---|---|---|
| Outside `.tmp_update/{bin,lib}` and `RetroArch/`, the ELF files Onion ships are in `miyoo/app` (3), `miyoo/lib` (47, section 8), root `lib/` (7), `8188fu.ko`, `BIOS/capsimg.so`, and 11 package folders of `static/packages` (Gmu, PixelReader, DraStic, OpenBOR, FAKE-08, PICO-8, ScummVM, GnGeo, PCSX standalone, AdvanceMENU's `xml2info`, 240pSuite's Core) | read | the ELF scan (section 6, step 1) |
| Gmu: `Gmu Music Player 0.10.2-RC1`; libraries `reference libFLAC 1.3.2 20170101`, `libopus 1.3`, `Xiph.Org libVorbis 1.3.6`, `libopenmpt-0.4.3`, `libpng version 1.6.36`, `libjpeg-turbo version 1.5.2 (build 1:1.5.2-2+deb10u1)`; the decoder plugins and most libraries are `GCC: (Debian 8.3.0-2)` builds with VFPv3-D16, `gmu.bin` and `frontends/sdl.so` carry the A7 attributes; in the tree since `824a63f9` (2023-03-13) | read | `strings`, `readelf`, `git log` |
| Gmu's project page lists `gmu-0.10.1` as its newest release; `jhe2/gmu` was pushed 2026-08-02 | read | `https://wejp.k.vu/projects/gmu/`; `gh search repos` |
| PixelReader `reader` (C++) is v0.6 per `9ab7e9e1` ("Update PixelReader to v0.6 (#1208)", 2023-10-18); `ealang/pixel-reader`'s latest release is v0.6 (2023-09-10); its libraries are libxml2, libzip 1.5.2, liblzma 5.2.4, zlib 1.2.11 | read (latest); claim (shipped version) | `gh api`, `git log`, `strings` |
| DraStic says `Version r2.5.0.4`, built with Ubuntu/Linaro 5.4.1; its `libSDL2-2.0.so.0` carries build paths `/home/steward/Data/nds/sdl2` (steward-fu's Miyoo SDL2); added in `10676136` ("FEAT: Drastic integration (#1281)", 2023-12-13); `steward-fu/nds` released `v1.9-rc1` on 2026-12-04 with `drastic_miyoo-mini-plus_v1.9-rc1.zip` | read | `strings`, `git log`, `gh api repos/steward-fu/nds/releases/latest` |
| The PICO-8 package's `libSDL2-2.0.so.0` was built against `/opt/mmiyoo/arm-buildroot-linux-gnueabihf/sysroot` and changed in `dfc7375d` (2024-05-09, mouse/menu fixes in the SDL2 lib); `libcrypto.so.1.1` is `OpenSSL 1.1.1n 15 Mar 2022`; `libexpat` is `expat_2.5.0` | read | `strings`, `git log` |
| OpenBOR: `OpenBOR v4.0 Build 0 (commit hash: b00efbc), Compile Date: Apr 22 2022`, from `2bed8027` (2022-11-09); `DCurrent/openbor` latest release `v7533` (2024-01-01) | read | `strings`, `git log`, `gh api` |
| FAKE-08: `versionstr = "v0.0.2.19"`, from `bcbb771e` (2023-01-02); upstream tags up to `v0.0.2.20`; upstream has `platform/miyoomini` with the A7 flags | read | `strings`, `git log`, `gh api repos/jtothebell/fake-08` |
| PCSX standalone: `PCSX-ReARMed r23-98-g8987ee2` (`114109a5`, 2023-01-04) plus `pcsx-fromMiyoo` (Arm GNU 8.2, A7 attributes); `plugins/gpu_peops.so` is truncated ("missing section headers at 589024"); `notaz/pcsx_rearmed` tag `r26` dated 2026-03-29 | read | `strings`, `file`, `gh api` |
| GnGeo: no version string beyond `Gngeo`; from `13fc96b7` (2023-12-17) | read | `strings`, `git log` |
| SearchFilter, DinguxCommander and Terminal are pinned at `fc95ef8` (2023-07-13), `7314f86` (2022-09-03) and `b8d6f98` (2023-09-03), each the `HEAD` of its OnionUI repository today | read | `git submodule status`; `gh api repos/OnionUI/<repo>/commits/HEAD` |

These are local-media apps and emulators: none listens on the network as far as their launch scripts go (**inference**; the scripts were not read one by one), and no CVE was looked up for them.

## 8. Not inventoried: Cores, Stock's files and the firmware's tools

**Cores left out**: `static/packages/App/Display Calibration (240pSuite)/App/240pSuite/snes9x2005_plus_libretro.so` (ARMv6 Raspbian build) and `static/dist/BIOS/capsimg.so` (PUAE's IPF library, `Raspbian 6.3.0`, ARMv6) are Core files and belong to the Core work of #3, as do RetroArch and its 110 Cores.

**Stock's or Miyoo's own files that Onion copies** (exempt from #120 as closed vendor files when they are; **read**: `readelf`, `strings`, the device scan):

| Where | Files |
|---|---|
| `.tmp_update/bin` | `MainUI-283-clean/expert`, `MainUI-354-clean/expert` (Stock MainUI, patched; Arm GNU 8.2-2018-08; VFPv3 default) |
| `miyoo/app` | `audioserver` (Arm GNU 8.2; links `libmi_ao`, `libmi_gfx`, `libssgfx`, `libshmvar`) |
| `miyoo/lib` (`libwifi_api.so` here needs `pow@GLIBC_2.29`, section 1.1) | the SDL 1.2 family (`libSDL-1.2.so.0.11.4`, `SDL_image` 0.8.4, `SDL_mixer` 0.12.0, `SDL_ttf` 0.10.1), `libasound`, `libatopology`, `libfreetype` 6.17.1, `libpng` 1.2.56, `libz` 1.2.8 and 1.2.11, `libbz2` 1.0.6, `libltdl` 7.3.1, `libmad` 0.2.1, `libnl-tiny`, `libpadsp`, `librsautil`, `libssgfx`, `libtmenu`, `libwifi_api`, `libautoflip`, `libshmvar`; plus Onion's own `libgamename.so` (copied over by `Makefile:157`) |
| root `lib/` | `libshmvar.so`, `libpng.so` (1.2.56, build paths under `/home/alfchen/ProjectData/miyoo_sigmastar/ssd202/`) |
| `static/build` | `8188fu.ko`, the Wi-Fi driver module (Arm GNU 8.2, VFPv2, kernel object) |

The Miyoo engineer's OpenWrt/TrimUI builds (rows 8, 14, 15, 16, 37) are vendor builds but not files of this device's Stock firmware: the scan shows Stock carries OpenSSL 1.0.0 in `/config/lib` and no `wpa_supplicant` binary in `/customer/app` (**read**, `2-firmware-libs.txt`, `1-system.txt`). The SDL and audio libraries are covered by `research/wifi-and-libraries:docs/research/sdl-sqlite-on-the-card.md` and `research/audioserver:docs/research/audioserver.md`.

**Stock firmware tools Onion runs but does not ship**: BusyBox 1.20.2 applets, among them `telnetd` (Onion's Telnet service, `update_networking.sh:336`), `udhcpc`, `ping`, `nslookup`. Stock starts `telnetd -l sh` on its own; Onion kills it at its first networking check (`update_networking.sh:317-323`), so an unauthenticated root shell on port 23 exists from Stock's start-up until then if Wi-Fi is already up (**read** for the code and comment; **inference** for the window). Branch `integration/busybox-1` (PR #136) replaces them with BusyBox 1.38.0 built from source (row 38): it links its applets into `/tmp/applets`, first in `PATH`, with names already in `.tmp_update/bin` winning (ADR 0006 on that branch), and keeps `tcpsvd`, `ftpd` and `telnetd`.

## 9. Open questions and unknowns

- **Exact versions not determined**: libnl (3.x), SDL_gfx (2.0.x), AdvanceMAME, green, jbig2dec, gumbo, the OpenWrt uclient/libubox/ustream snapshot, the glibc version of the shipped `libcrypt.so.1`/`libutil.so.1`, OpenSSH `sftp-server` (bounded to 8.0–8.4), GnGeo, and the libmodplug, mpg123, speex and tremor libraries of Gmu.
- **Where green and GnGeo come from**, and what source the shipped PCSX standalone and AdvanceMAME were built from; without it they cannot be rebuilt as they are.
- **Whether the vendor's wpa_supplicant 2.6 has the KRACK and CVE-2018-14526 backports.** The binary has no patch level; only a protocol test would tell.
- **The `-MM` Dropbear changes.** The source repository is gone; a rebuild should be compared with the old binary's behaviour on the device (blank-password root with `-B`, `onion` with `-R`, SFTP).
- **File Browser database compatibility** from 2.26.0 to 2.63.x, and whether the `config set` flags Onion uses still exist. Not tested.
- **Which `-O` level each program should get.** #120 asks for a measured level per program; only BusyBox has been measured (`-O2`). The `-O2` in this note's recipes is a placeholder.
- **Whether 7-Zip 26.06 builds with GCC 8 under its `-Werror`**, whether current OpenSSH `sftp-server` builds without zlib, and whether NTP still needs `--with-yielding-select` when cross-compiling: none was tried.
- **A toolchain for poppler 26.x** (C++23): no GCC ≥ 11 cross compiler against a glibc 2.28 sysroot exists in the Fork today.
- **Miyoo SDL2**: current `ffplay`, OpenBOR and any SDL2 program need a Miyoo Mini SDL2; steward-fu's fork is what DraStic and PICO-8 bundle, but which fork and version to standardise on was not looked into.
- **Who depends on `lib/parasyte` being on the global `LD_LIBRARY_PATH`.** poppler does (for `libpng16`, `libjpeg.so.9`, `libtiff.so.5`); the ports and other apps were not traced.
- **CVE-2026-1933 (Samba reparse points) and CVE-2026-120377** were not assessed against Onion's `smb.conf`; the latter's announcement page did not load. CVEs were not looked up for rows 38–48.
- **Out of scope but networked**: `runtime.sh:450` writes `network_cmd_enable = "true"` into RetroArch's config, which makes RetroArch listen for network commands (UDP 55355 by RetroArch's default, not checked here) whenever it runs.
