# Compiling Onion for the Miyoo Mini Plus's own processor

Researched 2026-12-01 on the `integration/wave-1` tree. Builds on `docs/research/miyoo-mini-plus-cores-memory-versions.md` (the "earlier note"). Nothing was run on the device, nothing was compiled, no Docker was used.

Source key: `repo:path:line` is this repository. `gh:owner/repo path` is a file read through the GitHub API on 2026-12-01. `ELF:<file>` is "read from the binary" `static/build/RetroArch/.retroarch/cores/<file>`, parsed with a standard-library Python script (`.ARM.attributes` and `.comment` sections, and the `$a`/`$t` mapping symbols). `GCC 8.3` is `gcc.gnu.org/onlinedocs/gcc-8.3.0/gcc/`. `kernel` is `torvalds/linux` tag `v4.9`.

## Summary

1. **The processor is a Cortex-A7** (ARMv7-A, VFPv4-D32, NEON, hardware integer divide in ARM and Thumb, LPAE, virtualization extensions). The exact GCC options are `-mcpu=cortex-a7` (or `-march=armv7ve+simd -mtune=cortex-a7`, which is what Onion's own toolchain wrapper config and RetroArch use) with `-mfpu=neon-vfpv4 -mfloat-abi=hard -marm`. The rustc equivalent is `-C target-cpu=cortex-a7`. The `armv7-unknown-linux-gnueabihf` target alone targets generic ARMv7-A with VFPv3-D16 and **no NEON**.
2. **Onion's own build files already target it**, for the C (`-marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -march=armv7ve`), for RetroArch (`-Ofast -ffast-math -flto`, same CPU flags) and for the Rust Ports (`target-cpu=cortex-a7`, `opt-level="s"`, LTO, `panic=abort`). Two findings need a decision, not an experiment: the C of Onion has **no `-O` level** in the shared flags, so most of it is built at `-O0` (the GCC default), and `keymon`, `clock` and `jpg2png` are the only ones that set `-Os`.
3. **The prebuilt cores are mostly not built for this CPU.** Of the 110 `.so` files in the tree (the earlier note's "269" counts the 159 `.info` files too), **50 are generic ARMv7-A with VFPv3-D16 (no NEON)** and **18 are ARMv6**. Only 12 carry the A7 flags (`7VE`, VFPv4, NEON). Among the default cores: **gambatte, gpsp, mednafen_supafaust, mame2003_plus and the fbalpha2012 CPS1/CPS2 cores are the no-NEON ARMv7 build; picodrive and mednafen_pce_fast are ARMv6 builds; fceumm and pcsx_rearmed have VFPv4+NEON.** All were compiled by other people's toolchains (Debian 8.3.0, Raspbian 8.3.0, Ubuntu/Linaro 5.4.0 and 7.5.0), with no build recipe in this repository or in the OnionUI organisation.
4. **Upstream libretro has a ready recipe for exactly this CPU**: `platform=classic_armv7_a7` in every default core's Makefile, `-Ofast -flto=4 -fwhole-program ... -marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -march=armv7ve`. The `platform=miyoo` branches are for the **original Miyoo (ARM926EJ-S, ARMv5TE)** and must not be used. Only gpSP has a `platform=miyoomini` branch.
5. **Gain.** No primary source gives a number. Compiler options can matter for the C interpreters and software renderers (gambatte, fceumm, supafaust, mame2003_plus, fbalpha2012, snes9x, mgba); they cannot matter much for the hot path of gpSP, PicoDrive and PCSX ReARMed, which is a hand-written ARM dynarec plus assembly (the dynarec output is not compiled by GCC). What does not depend on the core's own code is the rest: audio, video filters, input. The smallest experiment is gambatte and mame2003_plus (or fceumm) rebuilt with the upstream `classic_armv7_a7` branch against the Onion toolchain, measured with RetroArch's own frame-time display on a fixed save state at a fixed clock (section 4).

---

## 1. The processor and the options that target it

### 1.1 What the device reports

| Fact from the device (brief, 2026-12-01) | Reading | Source |
|---|---|---|
| `CPU implementer 0x41`, `architecture 7`, `variant 0x0`, `part 0xc07`, `revision 5` | ARM Ltd, **Cortex-A7**, r0p5. The kernel defines `ARM_CPU_PART_CORTEX_A7 0x4100c070`, and the part mask `0xff00fff0` makes `0xc07` match it | `kernel arch/arm/include/asm/cputype.h:75,79` |
| `Features: half thumb fastmult vfp edsp thumbee neon vfpv3 tls vfpv4 idiva idivt vfpd32 lpae evtstrm` | `neon` + `vfpv4` + `vfpd32`: NEON with VFPv4 and 32 double registers. `idiva`/`idivt`: hardware divide in ARM and Thumb state. `lpae`: large physical address extension. `thumb`/`thumbee`: Thumb-2 and ThumbEE | the brief; names as the kernel prints them |
| 2 processors, `SStar Soc` | two Cortex-A7 cores; Onion's cores are single-threaded emulators, so the second core only matters for RetroArch's threaded video or audio (both off in the tree, earlier note section 1.0) | the brief; `repo:static/configs/RetroArch/.retroarch/retroarch.cfg` |
| `cpufreq` table 400 to 1200 MHz, `ondemand`; Onion's `cpuclock` goes beyond it | see 4.5 | the brief; earlier note section 1.0 |
| Kernel built by `GNU Toolchain for the A-profile Architecture 8.2-2018-08`, glibc 2.28 | the firmware's own userland and libs come from GCC 8.2.1 | the brief |

**Not read:** Arm's own Technical Reference Manual for the Cortex-A7 (`developer.arm.com/documentation/ddi0464`) is rendered by JavaScript, `curl` returned an empty shell and the browser extension was not connected in this session. The claims about Cortex-A7 features above therefore rest on the device's `/proc/cpuinfo` (what the kernel detected) and on GCC's and LLVM's own CPU tables (below), not on a quote from Arm's manual.

### 1.2 GCC options

GCC 8.3 manual, "ARM Options":

| Option | What the manual says | Value for this device |
|---|---|---|
| `-mcpu=name` | "GCC uses this name to derive the name of the target ARM architecture (as if specified by -march) and the ARM processor type for which to tune for performance (as if specified by -mtune)"; `-march`/`-mtune` override the matching part | `-mcpu=cortex-a7` is in the permitted list |
| `-mtune=name` | tunes scheduling and costs without changing the instruction set; `cortex-a7` is a permitted name | `-mtune=cortex-a7` |
| `-march=armv7ve` | "The extended version of the ARMv7-A architecture with support for virtualization"; adds hardware divide in ARM state over `armv7-a` | `-march=armv7ve` |
| `-march=armv7ve+simd` | the `+simd` extension is "The Advanced SIMD (Neon) v2 and the VFPv4 floating-point instructions" (alias `+neon-vfpv4`) | NEON v2 + VFPv4 |
| `-mfpu=neon-vfpv4` | permitted name; `auto` (default) picks from `-mcpu`/`-march` | `-mfpu=neon-vfpv4` |
| `-mfloat-abi=hard` | the firmware's ABI is hard-float (`/lib/ld-linux-armhf.so.3`) | `-mfloat-abi=hard` |
| `-marm` / `-mthumb` | "The default for most configurations is to generate code that executes in ARM state" | `-marm` (what Onion uses everywhere) |

Equivalent full spellings: `-mcpu=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -marm`, or what the repository uses: `-marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -march=armv7ve[+simd]`. Source: GCC 8.3 "ARM Options" (`gcc.gnu.org/onlinedocs/gcc-8.3.0/gcc/ARM-Options.html`).

The toolchain Onion builds with is configured for the same CPU by default: the Buildroot config that produces it sets `BR2_GCC_TARGET_CPU="cortex-a7"`, `BR2_GCC_TARGET_FPU="neon-vfpv4"`, `BR2_ARM_EABIHF=y`, `BR2_ARM_INSTRUCTIONS_ARM=y`, `BR2_TOOLCHAIN_EXTERNAL_ARM_ARM=y` (the Arm A-profile GNU toolchain) (`gh:shauninman/miyoomini-toolchain-buildroot support/miyoomini.config`). `gh:OnionUI/dev-miyoomini-toolchain README.md` says the blobs include "GNU Toolchain for the A-profile Architecture 8.3-2019.03". I could not open the image (no Docker), so whether a bare `arm-linux-gnueabihf-gcc` with no flags defaults to cortex-a7 or to the Arm toolchain's own default is **not established**; every Onion makefile passes the flags explicitly.

### 1.3 rustc options

| Item | Value | Source |
|---|---|---|
| Target `armv7-unknown-linux-gnueabihf` | "Armv7-A Linux, hardfloat (kernel 3.2, glibc 2.17)", tier 2 | `rust-lang/rust` `compiler/rustc_target/src/spec/targets/armv7_unknown_linux_gnueabihf.rs`; platform-support page |
| Its default features | `+v7,+db,+dsp,+aclass,+perfmon,+vfp3d16,+thumb2`, the source comment says "ARMv7 without NEON or thumb-mode"; **VFPv3-D16, no NEON, no VFPv4, no hardware divide** | same file, tag `1.100.1` (the pinned toolchain), line 24; I also read it with `rustc --print target-spec-json` on the Mac |
| `-C target-cpu=cortex-a7` | "generate code specifically for a particular processor"; `rustc --print target-cpus` lists them | rustc book, codegen options |
| What LLVM's `cortex-a7` adds | the processor definition carries `ARMv7a, ProcA7, FeatureMP, FeatureVFP4, FeatureVirtualization, FeatureTrustZone` | `llvm/llvm-project` `llvm/lib/Target/ARM/ARM.td:188-198` (`main`) |
| `-C target-feature=+neon,+vfp4,+hwdiv,+hwdiv-arm` | the explicit way; features accumulate (`+`/`-`, later wins) | rustc book, `target-feature` |
| `thumbv7neon-unknown-linux-gnueabihf` | the stock target with NEON, but it generates Thumb-2 | rustc book, `arm-linux` page |

**Not established:** the exact feature set `cortex-a7` yields in rustc 1.100.1 (whether NEON and hardware divide come on with the CPU name alone). The ARM target's `rustc --print cfg` shows no `target_feature` entries on stable, and the ARM target is not installed on the Mac, so I could not emit assembly. The check is one command, in section 4.4.

The Fork's workspace sets `-C target-cpu=cortex-a7` for the ARM target (`repo:.cargo/config.toml`, `rustflags`). The Ports are therefore already built for the CPU, and `+neon` use depends on LLVM.

---

## 2. How each thing Onion ships is compiled today

### 2.1 Summary table

| Component | Compiler | Options that matter | Matches the A7? | Source |
|---|---|---|---|---|
| Onion's C (`src/*`) | the toolchain's GCC (version not read; Arm A-profile 8.3 per its README) | `-marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -march=armv7ve`, `-Wall`, **no `-O`** except `keymon` (`-Os`), `clock` (`-Os -flto`) | CPU yes; **optimisation level mostly `-O0`** | `repo:src/common/config.mk:48`; `repo:src/common/commands.mk:12`; `repo:src/keymon/Makefile:10`; `repo:src/clock/Makefile:7` |
| `jpg2png` | same | `-Os -marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -march=armv7ve+simd -ffunction-sections` | yes | `repo:src/jpg2png/Makefile:2,12` |
| RetroArch (`OnionUI/RetroArch-patch`) | `/opt/miyoomini-toolchain/bin/arm-linux-gnueabihf-gcc` (the device's RetroArch reports GCC 8.3.0) | `-marm -mtune=cortex-a7 -march=armv7ve+simd -mfpu=neon-vfpv4 -mfloat-abi=hard -ffast-math -fomit-frame-pointer -ffunction-sections -fdata-sections`, release `-Ofast -DNDEBUG`, `-flto` on compile and link, `-Wl,--gc-sections -s`, `HAVE_NEON=1`, `-DHAVE_ARM_NEON_ASM_OPTIMIZATIONS` | **yes**, fully | `gh:OnionUI/RetroArch-patch src/Makefile.miyoomini` (`LTO = -flto`; `DEF_FLAGS`; `-Ofast` in the non-debug branch) |
| Rust Ports | rustc 1.100.1, links with the toolchain's GCC | `target-cpu=cortex-a7`, `opt-level="s"`, `lto=true`, `codegen-units=1`, `strip`, `panic="abort"`, `--locked` | CPU yes; size-optimised | `repo:.cargo/config.toml`; `repo:Cargo.toml` `[profile.release]`; `repo:rust-toolchain.toml`; `repo:ports.mk` (`CARGO_BUILD := cargo build --release ...`) |
| Prebuilt cores (110 `.so`) | whoever built each (see 2.3) | mixed | **mostly no** | ELF, 2.2 |
| Toolchain image | `aemiii91/miyoomini-toolchain@sha256:e5123590...` plus rustup and qemu | `CC_armv7_unknown_linux_gnueabihf=/opt/miyoomini-toolchain/usr/bin/arm-linux-gnueabihf-gcc` | n/a | `repo:Dockerfile` |

The shared C flags are in `repo:src/common/config.mk:47-49`: `CFLAGS := $(CFLAGS) -marm -mtune=cortex-a7 ... -march=armv7ve -Wl,-rpath=...`, compiled as `$(CC) $(CFLAGS) -std=gnu18 -c` (`repo:src/common/commands.mk:12`). The GCC 8.3 manual says "-O0 Reduce compilation time and make debugging produce the expected results. This is the default." So `batmon`, `tweaks`, `gameSwitcher` and the rest, which do not add `-O`, are `-O0`; only the makefiles above add `-Os`. I did not confirm this on a built binary (none is in the tree for the C; `static/build/.tmp_update/bin` holds third-party prebuilts and MainUI, not Onion's own C).

I did not find where `UNION_PLATFORM=miyoomini` and `CROSS_COMPILE` are set (they come from the toolchain image's environment; no Docker to read it). If `PLATFORM` stayed `linux`, the A7 branch in `config.mk` would not apply.

`repo:Dockerfile` and `.github/scripts/toolchain.sh` set no compiler flags. The Fork's Rust `cargo` profile is the only one in the tree.

### 2.2 The prebuilt cores, read from the binaries

I read the build attributes of **all 110 `.so` files** (the 159 other files in the `cores/` folder are `.info` text). Decoding: `Tag_CPU_arch 10` = ARMv7, `6` = ARMv6, `14` = ARMv8-A; `Tag_FP_arch` 2 = VFPv2, 3 = VFPv3, 4 = VFPv3-D16, 5 = VFPv4; `Tag_Advanced_SIMD_arch` 1 = NEON, 2 = NEON with fused multiply-accumulate (VFPv4 level); `Tag_THUMB_ISA_use` 2 = Thumb-2 allowed, 1 = Thumb-1; `Tag_DIV_use` 2 = hardware divide allowed. The `.comment` section is empty on cores built with `-fno-ident`, which is part of the A7 recipe below.

Classes over all 110 files (read from the binaries):

| Class | Files | Meaning |
|---|---|---|
| ARMv7, VFPv3-D16, no Advanced SIMD | 50 | generic ARMv7-A (Debian or Ubuntu default): no NEON, 16 FP registers, no hardware divide |
| ARMv7, VFPv3, NEON | 16 | NEON v1 (`-mfpu=neon`) |
| ARMv6 (VFPv2, or VFPv3+NEON) | 18 | Raspberry Pi toolchain: ARMv6 |
| ARMv7, VFPv4, NEON v2 + divide | 12 | the A7 recipe (`7VE`) |
| ARMv7, VFPv4, no NEON | 9 | |
| ARMv7, VFPv4, NEON v1 | 4 | |
| ARMv8-A | 1 | `km_duckswanstation_xtreme_amped` (built for ARMv8 in AArch32; it still runs on the A7 only if it has no ARMv8-only instructions; not investigated) |

The default cores and the ones the earlier note names:

| Core | `Tag_CPU_name` / arch | FP | Adv. SIMD | Div | Compiler (`.comment`) |
|---|---|---|---|---|---|
| `gambatte` | 7-A / v7 | VFPv3-D16 | none | allowed | GCC (Debian 8.3.0-2) 8.3.0 |
| `gpsp` | 7-A / v7 | VFPv3-D16 | none | n/a | GCC (Debian 8.3.0-2) 8.3.0 |
| `fceumm` | 7-A / v7 | VFPv4 | NEON v2 | allowed | GCC (Ubuntu/Linaro 7.5.0-3ubuntu1~18.04) 7.5.0 |
| `mednafen_supafaust` | 7-A / v7 | VFPv3-D16 | none | n/a | GCC (Debian 8.3.0-2) 8.3.0 |
| `picodrive` | **6 / v6** | VFPv3 | NEON v1 | n/a | GCC (Raspbian 8.3.0-6+rpi1) 8.3.0 |
| `mednafen_pce_fast` | **6 / v6** | VFPv2 | none | n/a | GCC (Raspbian 8.3.0-6+rpi1) 8.3.0 |
| `mednafen_pce` | 7-A / v7 | VFPv3-D16 | none | n/a | GCC (Debian 8.3.0-2) 8.3.0 |
| `pcsx_rearmed` | 7-A / v7 | VFPv4 | NEON v2 | allowed | GCC (Debian 8.3.0-2) 8.3.0 |
| `mame2003_plus` | 7-A / v7 | VFPv3-D16 | none | n/a | GCC (Debian 8.3.0-2) 8.3.0 |
| `fbalpha2012` | 7-A / v7 | VFPv3-D16 | none | n/a | GCC (Ubuntu/Linaro 5.4.0-6ubuntu1~16.04.9) 5.4.0 |
| `fbalpha2012_cps1` | 7-A / v7 | VFPv3-D16 | none | n/a | GCC (Ubuntu/Linaro 5.4.0) |
| `fbalpha2012_cps2` | 7-A / v7 | VFPv3-D16 | none | n/a | GCC (Ubuntu/Linaro 5.4.0) |
| `fbalpha2012_cps3` | 7-A / v7 | VFPv3 | NEON v1 | allowed | GCC (Arm A-profile 8.2-2018-08 (arm-rel-8.23)) 8.2.1 |
| `fbalpha2012_neogeo` | 7-A / v7 | VFPv3 | NEON v1 | allowed | GCC (Arm A-profile 8.2-2018-08 (arm-rel-8.23)) 8.2.1 |
| `snes9x` (mainline) | 7-A / v7 | VFPv3-D16 | none | n/a | GCC (Debian 8.3.0-2) 8.3.0 |
| `snes9x2002` / `2010` | 7-A / v7 | VFPv3-D16 | none | n/a | Ubuntu/Linaro 5.4.0 / Debian 8.3.0-2 |
| `mgba` | 7-A / v7 | VFPv3-D16 | none | n/a | GCC (Debian 8.3.0-2) 8.3.0 |
| `nestopia`, `gearboy`, `genesis_plus_gx`, `fbneo` | 6 / v6 | VFPv2 | none | n/a | GCC (Raspbian 8.3.0-6+rpi1) 8.3.0 |

Further observations, all read from the binaries:

- For the cores I looked at in detail, the code is in ARM state: the `$a`/`$t` mapping symbols give ARM-state regions of 150 to 1100 KB against a few hundred bytes of Thumb (gambatte, gpsp, fceumm, picodrive, pce_fast, pcsx_rearmed). `supafaust`, `mame2003_plus` and the FBA cores are stripped of those symbols, so I did not read them. This is the `-marm` of the recipes; it is a rough count, not a disassembly.
- `Tag_FP_arch` is the maximum over all objects in the link, so VFPv3-D16 means no object (including hand-written assembly) used a wider FPU. It does not say whether the Advanced SIMD code paths a core compiles in (for example `HAVE_NEON`) are used; for the "none" rows the compiler could not have emitted NEON.
- 12 files have an empty `.comment` and `7VE`/`Cortex-A7` names: they were built with `-fno-ident` and `-march=armv7ve` or `-mcpu=cortex-a7`, which matches the A7 recipe below, but I cannot say who built them.
- Neither a "built on" date nor a source commit is in any binary. Git history says when each file entered the tree (e.g. `gpsp` 2026-01-21, commit `970aaef0`, "At commit libretro/gpsp@6250979f"; `pcsx_rearmed` 2023-01-04, `114109a5`; `picodrive` and `mednafen_pce_fast` 2022-09-02, `ba4ba05d`).

### 2.3 Where the cores come from

- **Not from this repository's build.** `Makefile` has no core target; `grep` for a cores build in `Makefile`, `ports.mk`, `.github/` and `src/` finds none.
- **Not from an OnionUI repository.** The organisation's repositories (read with `gh repo list OnionUI`) are `Onion`, `RetroArch-patch`, `dev-miyoomini-toolchain`, `onionui.github.io`, `Themes`, `Ports-Collection`, `SearchFilter`, `app-Terminal`, `app-DinguxCommander`, `MainUI-issues`, `lib-sqlite3` and a fork of `RetroArch`. None builds cores.
- **They were committed as binaries by contributors**, with the commit message naming the source: "Core updates" (`8a605d52`, Aemiii91), "Schmurtzm onion4.x cores updates" (`2bed8027`, a contributor's batch), "Schmurtz update pcsx" (`114109a5`), "Update gpSP to latest" (`970aaef0`), and the initial v4 release (`ba4ba05d`). The toolchains in `.comment` (Debian 8.3.0, Raspbian 8.3.0, Ubuntu 16.04 and 18.04, Linaro 7.5, Arm 8.2 and 8.3, Buildroot 4.9.3 and 6.5) show several unrelated builders. A single build recipe does not exist in the tree.

### 2.4 How upstream libretro builds each default core for this device

`platform=classic_armv7_a7` (comment "NESC, SNESC, C64 mini") is in the Makefile of every default core below except the FBA2012 Neo Geo/CPS1/CPS2/CPS3 repositories, whose Makefiles I could not fetch by path (not established). Every one passes the same CPU flags:

| Core (repository, Makefile) | `classic_armv7_a7` flags | Notes |
|---|---|---|
| gambatte (`libretro/gambatte-libretro`, `Makefile.libretro`) | `-Ofast -flto=4 -fwhole-program -fuse-linker-plugin -fdata-sections -ffunction-sections -Wl,--gc-sections -fno-stack-protector -fno-ident -fomit-frame-pointer -falign-functions=1 -falign-jumps=1 -falign-loops=1 -fno-unwind-tables -fno-asynchronous-unwind-tables -fno-unroll-loops -fmerge-all-constants -fno-math-errno -marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard`, then `-march=armv7ve` (GCC 4.9 or newer), and `-static-libgcc -static-libstdc++` (GCC 5 or newer) | accepts `unix-armv7-hardfloat-neon` as the same branch |
| gpsp (`libretro/gpsp`, `Makefile`) | the same block, `CPU_ARCH := arm`, `HAVE_DYNAREC = 1` | **also `platform=miyoomini`**: same flags, `/opt/miyoomini-toolchain/usr/bin/arm-linux-gcc`, builds `gpsp_plus_libretro.so`, `MMAP_JIT_CACHE = 1`, `HAVE_NEON = 1` |
| fceumm (`libretro/libretro-fceumm`, `Makefile.libretro`) | the same block, `HAVE_NEON = 1`, `USE_DYNAREC = 1` | |
| supafaust (`libretro/supafaust`, `Makefile`) | the same block, `HAVE_NEON = 1`, `ARCH = arm` | |
| picodrive (`libretro/picodrive`, `Makefile.libretro`) | `-Ofast -flto=4 -fuse-linker-plugin -marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard`, `-march=armv7ve`, `HAVE_NEON = 1` | no `-fwhole-program` |
| pcsx_rearmed (`libretro/pcsx_rearmed`, `Makefile.libretro`) | `-Ofast -flto=auto -fuse-linker-plugin -marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard`, `-march=armv7ve`, `HAVE_NEON_ASM = 1`, `ARCH = arm`, `DYNAREC = ari64` | |
| mednafen_pce_fast (`libretro/beetle-pce-fast-libretro`, `Makefile`) | `-DARM -Ofast -flto=4 -fwhole-program ... -marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard`, `-march=armv7ve`, `HAVE_NEON = 1` | |
| mame2003_plus (`libretro/mame2003-plus-libretro`, `Makefile`) | the same block, `ARCH = arm`, `HAVE_NEON = 1` | |
| fbalpha2012 (`libretro/fbalpha2012`, `svn-current/trunk/makefile.libretro`) | the same block, `HAVE_NEON = 1`, `BUILTIN_GPU = neon`, `USE_DYNAREC = 1` | |

**The `platform=miyoo` branches are the wrong device.** For gambatte, gpsp, fceumm, picodrive, pce_fast, mame2003_plus and pcsx_rearmed they pass `-march=armv5te -mtune=arm926ej-s` (or `-mcpu=arm926ej-s`) and `/opt/miyoo/usr/bin/arm-linux-gcc`, which is the original Miyoo's ARM926EJ-S. picodrive's branch also sets `LOW_MEMORY = 1` and `HAVE_ARMv6 = 0`; mame2003_plus's sets `USE_CYCLONE`/`USE_DRZ80` (ARM9-era assembly CPU cores). A core built with `platform=miyoo` would run on the Mini Plus but would not use the A7's FPU or divide, and would take assembly cores written for ARMv5.

The gpSP `miyoomini` branch comes from the Onion side (the Mini). The shipped `gpsp_libretro.so` is **not** from it: that branch would produce VFPv4/NEON attributes and a `gpsp_plus` file name, while the shipped file is VFPv3-D16 from Debian GCC 8.3.0-2 (ELF:gpsp_libretro.so).

---

## 3. What gain is plausible, and where

No primary source gives a speed-up number for any of this on a Cortex-A7. Every "how much" is **needs measuring**. What can be said from primary sources is where the compiler's work matters.

### 3.1 What the options change (GCC 8.3 manual)

| Option | What changes | Source |
|---|---|---|
| `-mcpu`/`-march=armv7ve` over generic `armv7-a` | the instruction set: `armv7ve` adds hardware integer divide in ARM state (`Tag_DIV_use`); `armv7-a` calls a library routine (`__aeabi_idiv`) for `/` and `%` | GCC 8.3 "ARM Options" for the architecture names; the divide detail is from the device's `idiva` flag and the attributes above, not quoted from the manual |
| `-mfpu=neon-vfpv4` over `vfpv3-d16` | FPU code: VFPv4 adds fused multiply-add and 32 double registers; NEON becomes available to the compiler and the register allocator | GCC 8.3 "ARM Options" (`-mfpu`, `+simd`) |
| `-mtune=cortex-a7` | instruction scheduling and cost tables only; no new instructions | GCC 8.3 "ARM Options" (`-mtune`) |
| `-O3` / `-ftree-vectorize` | "Perform vectorization on trees"; loop and SLP vectorizers "enabled by default at -O3" | GCC 8.3 "Optimize Options" |
| `-Ofast` | "-Ofast enables all -O3 optimizations. It also enables optimizations that are not valid for all standard-compliant programs. It turns on -ffast-math" | GCC 8.3 "Optimize Options" |
| `-ffast-math` | `-funsafe-math-optimizations` etc.: "may yield faster code for programs that do not require the guarantees" of IEEE; relevant because NEON floating-point is not IEEE compliant, so floating-point loops are only auto-vectorised when this is allowed (this last link is standard GCC behaviour I did not find quoted in the 8.3 manual; mark as **needs checking**) | GCC 8.3 "Optimize Options" |
| `-flto` | the optimizer sees all function bodies at link time ("as if they had been part of the same translation unit") | GCC 8.3 "Optimize Options" |
| no `-O` | `-O0`: "the default" | GCC 8.3 "Optimize Options" |

Two settings are therefore far larger than any `-mcpu` choice: **`-O0` versus `-O2`/`-O3`** (Onion's C) and **no NEON/VFPv4 versus NEON/VFPv4** (the 50 + 18 cores). The ELF attributes show the cores mostly were built optimised (only `-O` level is not visible in a stripped binary, so I cannot say it); what they lack is the A7 instruction set.

### 3.2 Which cores it can matter for

The cores' own documentation says where the hot code is:

| Core | Where the time goes, per its own documentation | Can compiler options matter? |
|---|---|---|
| **gpSP** | "features a dynamic recompiler ... It supports x86/x64, ARMv6/7 and ARMv8 and MIPS" (`gh:libretro/gpsp README.md:15-16`) | The generated code is emitted by the dynarec, not by GCC, so options do not touch it. They matter for the parts around it: video, sound, the interpreter fallbacks, and the dynarec's own C. **Little, needs measuring.** |
| **PCSX ReARMed** | "ARM architecture oriented (hence the name) with its MIPS->ARM dynamic recompilation and assembly optimizations"; "ARM/ARM64 dynamic recompiler by Ari64"; "NEON GPU by Exophase" (`gh:notaz/pcsx_rearmed README.md:8-17`) | Dynarec and the NEON GPU are hand-written. The shipped build already has VFPv4+NEON, so the remaining gap is small. **Little, needs measuring.** |
| **PicoDrive** | "originally created with ARM-based handheld devices in mind", with dynamic recompilers (`gh:libretro/picodrive README.md:8-10`); optimised assembly for ARM mp3 | Dynarecs for the SH2 and Z80/68k cores plus ARM assembly (`HAVE_ARMv6` in the Makefile). The shipped build is ARMv6, so it cannot use the divide instruction or VFPv4 in its C parts. **Only the C parts; needs measuring.** |
| **Gambatte** | C++ interpreter, no dynarec | **Yes.** Shipped build is no-NEON generic ARMv7. Gambatte is cheap per frame, so the gain may not matter at 60 fps; it still matters for fast-forward and for headroom at low clocks. |
| **FCEUmm** | C interpreter | Shipped build already has VFPv4/NEON (Ubuntu 7.5.0). Smaller gap. |
| **Beetle Supafaust** | C++; "designed to be very fast and reasonably accurate. It is fastest on ARM hardware" (earlier note, `lr-docs:mednafen_supafaust`) | **Yes**; shipped build is no-NEON generic ARMv7, upstream has a `classic_armv7_a7` branch with `HAVE_NEON = 1`. Whether the code has NEON paths is not read. |
| **mame2003_plus**, **fbalpha2012** | C interpreters of the arcade CPUs (the upstream `platform=miyoo` branch uses Cyclone/DrZ80 assembly CPU cores for ARM9 instead; the `classic_armv7_a7` branch of FBA sets `USE_DYNAREC = 1`, `BUILTIN_GPU = neon`) | **Likely yes** for the C interpreter parts, and these are the cores the earlier note says are slow for some romsets. The shipped builds are no-NEON generic ARMv7 (Debian 8.3, Ubuntu 5.4). |
| **mednafen_pce_fast**, **nestopia**, **gearboy**, **genesis_plus_gx**, **fbneo** | C/C++ interpreters | **Yes**; all are ARMv6 builds (Raspbian): no divide, VFPv2. `fbneo` is the one the earlier note says is too slow for some games. |

### 3.3 Where the gain is not the cores

RetroArch and the Ports are already built for the CPU. The one thing left there is RetroArch's `-Ofast -ffast-math -flto` (aggressive, already in use) and, for the Ports, `opt-level="s"` (smaller, not fastest). Ports run menus and tools, not in the emulation hot loop, so I would not expect a visible gain: **needs measuring only if a Port is shown to be slow** (none was reported).

---

## 4. The smallest experiment

### 4.1 What to rebuild first

1. **`mame2003_plus`** (or `fbalpha2012`): an interpreter-heavy C core, shipped as no-NEON generic ARMv7, and the class of core the earlier note names as too slow on some romsets. Biggest chance to see a result.
2. **`gambatte`**: the same class, deterministic, tiny, quick to build and to read the timing of. It also shows the effect on a core that is not slow.

Optionally a third, `mednafen_pce_fast`, to see an ARMv6-to-A7 change. Leave `gpsp` and `pcsx_rearmed` for later: they are the dynarec cases and `pcsx_rearmed` already has the A7 FPU/NEON attributes.

### 4.2 How to build

| Item | Choice | Source |
|---|---|---|
| Toolchain | the same image Onion uses: `/opt/miyoomini-toolchain/usr/bin/arm-linux-gnueabihf-gcc` (GCC 8.3, glibc 2.28 sysroot per the device and `dev-miyoomini-toolchain`) | `repo:Dockerfile`; `gh:OnionUI/RetroArch-patch src/Makefile.miyoomini` |
| Repository and target | the core's own repository, `make platform=classic_armv7_a7` (not `miyoo`) with `CC`, `CXX`, `AR` pointed at the toolchain's `arm-linux-gnueabihf-*` binaries (the A7 branch does not set them, it expects the environment to) | section 2.4 |
| Flags | use the branch as it is; the only decision is whether to keep `-fno-unroll-loops` and `-falign-*=1` (the recipe's size choices) | section 2.4 |
| Baseline | the shipped `.so` from the tree, **not** a rebuild without the A7 flags: the question is the shipped file against the A7 build | |
| Where the commit comes from | the shipped binaries record no commit; build the core at the commit nearest the one in the tree's history (for example gambatte 2023-05-29) so that code changes do not mix with compiler changes | section 2.2 |

Constraints:

- **glibc 2.28 and libstdc++.** The device has glibc 2.28 (`/lib/libc-2.28.so`). The toolchain's sysroot is the Arm GNU 8.3 toolchain's glibc; symbols newer than 2.28 would fail to load, so check with a symbol listing of the built `.so` (`objdump -T` inside the image) for `GLIBC_2.29` or newer. The A7 branch links `-static-libgcc -static-libstdc++` for GCC 5 or newer (section 2.4), so a C++ core (gambatte, supafaust) carries its own libstdc++ and does not depend on the device's: that is the safe default. Which `libstdc++` the firmware and Onion's `lib/` folders carry was **not read**; the earlier note does not list it either.
- **GCC 8.3** is old: C++17 library features newer than 8.3 will not compile in a core that moved on. Build the core at a commit that compiled with 8.x, which the Debian 8.3.0 builds in the tree prove existed for each default core.
- **LTO** (`-flto=4 -fwhole-program`) is in the recipe. Cost: long link times, much memory, and in this development environment, where the whole image is emulated on Apple Silicon, the compiler crashes at random (`docs/agents/dev-environment.md:9-10`, "run the command again"; RetroArch's build is called too long to finish at all, `:30`). A core is far smaller, but expect retries, and build with `-j` kept low. `-fwhole-program` needs the linker plugin (`-fuse-linker-plugin`) and breaks if the version script does not export the libretro symbols; the recipe's `link.T` handles that.
- **Profile-guided optimisation** (`-fprofile-generate`, `-fprofile-use`) is a second step: build instrumented, run on the device with the same content, bring back the `.gcda` files, rebuild. It needs the device's run to be the training run and the same GCC version on both sides. Not part of the first experiment; only try it if LTO alone shows a gain.

### 4.3 What to measure

On the device, one core at a time, shipped file against rebuilt file, swapped by file name in `.retroarch/cores/`:

| Variable | Setting |
|---|---|
| Content | one ROM per core, chosen where the core is under load (an arcade romset or a GB game with heavy effects), and one light one |
| State | the **same save state** loaded for every run (a state taken in the same scene) |
| Clock | fixed with `cpuclock` and the governor held at one speed (4.5), the same value for both builds |
| Metric | RetroArch's own statistics: Settings, Onscreen display, "Display Statistics" (frame time) and "Display Framerate" show FPS and frame time (`fps_show`, `statistics_show` in `retroarch.cfg`; the earlier note names `fps_show`). Read the minimum and the average over 60 seconds; also the same with fast-forward on, which turns frame time into throughput |
| Repeats | at least five runs per build, alternating builds, discarding the first (cold file cache and swap, see the earlier note section 2.5) |
| Not changed | video filters, run-ahead, rewind (all off in the tree), audio driver; wifi and services as in the tree |

The decision rule has to be set before measuring (a minimum fraction of average frame time saved, and no change in output). Check output equality as well: `-Ofast -ffast-math` can change emulation results; compare a short screen capture or audio hash of the same input script, otherwise a faster core could be a wrong one.

### 4.4 Rust Ports: one command

To settle what `target-cpu=cortex-a7` produces in rustc 1.100.1, inside the image (where the ARM target is installed): `rustc --edition 2024 --target armv7-unknown-linux-gnueabihf -C target-cpu=cortex-a7 -C opt-level=3 --emit asm` on a small file with a float loop and a division, and read the `.fpu`/`.eabi_attribute` lines, or run `readelf -A` on a built Port, and compare with `-C target-feature=+neon,+vfp4,+hwdiv-arm`. Then a Port's speed can only be compared if one is slow; none is known to be.

### 4.5 `cpuclock` and the measurement

The cpufreq table tops out at 1200 MHz and the governor is `ondemand` (the brief). Onion's `cpuclock` writes a clock beyond that (the earlier note: RetroArch honours a per-core `cpuclock.txt`, 100 to 2400 MHz accepted; the Onion docs give 1900 MHz as the Miyoo Mini Plus's top and 1800 recommended). Consequences for the comparison:

- With `ondemand` and no `cpuclock`, the frequency follows load, so a **faster build lowers its own clock** and can look the same in FPS while using less power; compare at a fixed frequency, and read the frequency from `/sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq` during the run.
- Above the table the clock is set outside the kernel's table; whether it holds under sustained load or throttles (heat, battery sag) is **not established**. Run the shipped and rebuilt cores back to back, alternately, and keep the unit at one temperature.
- Per-core `cpuclock.txt` is read by RetroArch at start, so use the same file for both builds and restart RetroArch between builds.
- Use one clock below the maximum (for example 1200 MHz, inside the table) for the main comparison, so a throttling or unstable overclock cannot masquerade as a build effect, and repeat once at the user's usual overclock.

---

## 5. Open questions that need a measurement on the device

| Question | Measurement |
|---|---|
| Does the A7 build of `mame2003_plus`/`fbalpha2012` run faster than the shipped file on a heavy romset, and by how much? | 4.3 |
| Does `gambatte` gain anything visible, or only fast-forward headroom? | 4.3, with fast-forward |
| Does a `picodrive` or `mednafen_pce_fast` rebuilt for A7 differ from the ARMv6 files? | 4.3 |
| Does `gpsp` or `pcsx_rearmed` change at all? (the expectation is no) | 4.3 |
| Does `-Ofast -ffast-math` change any core's output? | scripted input, compare a capture |
| Do the rebuilt `.so` files load against the device's glibc 2.28 and libstdc++? | `objdump -T` for the newest `GLIBC_*` and `GLIBCXX_*` versions; the first launch on the device |
| Which libstdc++ do the firmware and Onion's `lib/` folders carry? | `strings` on the device's `libstdc++.so.6` for `GLIBCXX_3.4.*` |
| What does a bare `arm-linux-gnueabihf-gcc -Q --help=target` default to inside the toolchain image? | run it in the image |
| Does `UNION_PLATFORM=miyoomini` actually apply in the image, so that `config.mk` passes the A7 flags? | `docker run ... env`; or `-v` build output |
| Is Onion's C really `-O0` (outside `keymon`, `clock`, `jpg2png`), and does it matter? | `readelf -p .comment` is not enough; look at a build log (`COMPILE_CC_OUT` prints the command) and time a UI that redraws (`gameSwitcher`, `tweaks`) |
| What does `-C target-cpu=cortex-a7` enable in rustc 1.100.1? | 4.4 |
| Does the overclocked clock hold under a 60-second load? | `scaling_cur_freq` or a cycle counter during the run, plus temperature |
| Who built the 12 `7VE` cores, and the 18 ARMv6 ones? | not recoverable from the binaries; the PRs that added them (`git log -- <file>`) name the contributor at best |
