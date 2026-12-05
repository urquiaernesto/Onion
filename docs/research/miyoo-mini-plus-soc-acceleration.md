# The Miyoo Mini Plus's SoC: what it accelerates, and what that changes in the PicoDrive and PCSX ReARMed measurement plan

Researched 2026-12-01 on the `integration/wave-1` tree. Builds on `compiling-for-the-miyoo-mini-plus-cpu.md` ("CPU note"), `optimising-cores-and-retroarch.md` ("optimising note"), `device-inventory.md` ("inventory") and `miyoo-mini-plus-cores-memory-versions.md` ("cores note"), and does not repeat them. Nothing was built, nothing was run on the device, no Docker was started. Downloads (Arm PDFs, headers, sources) were read in the session scratchpad only.

## Source key

| Tag | Meaning |
|---|---|
| `repo:path:line` | a file of this repository (`ffda4198`) |
| `ELF:<file>` | `nm`/`strings` of `static/build/RetroArch/.retroarch/cores/<file>` on the Mac |
| `TRM` | Arm DDI 0464F, *Cortex-A7 MPCore TRM r0p5*, https://documentation-service.arm.com/static/602cf701083323480d479d18 (the PDF is reachable by `curl`; 269 pages; page numbers are the manual's) |
| `NEON-TRM` | *Cortex-A7 NEON Media Processing Engine TRM r0p5*, https://documentation-service.arm.com/static/5fa68fac7ac3233011edae44 |
| `linux:<path>` | `torvalds/linux` at `693c2e04` (master, 2026-12-01) unless a tag is given (`v4.9`). URL form `https://github.com/torvalds/linux/blob/<ref>/<path>` |
| `SDK:<header>` | SigmaStar `MI_*` headers as shipped in the Miyoo Mini toolchain copy `steward-fu/sdl2` `mini/inc/` at `0631abc8` (`mi_sys.h` declares API version 2.15). Third-party copy of the vendor header; the device's own `libmi_*.so` was not diffed against it |
| `RA-patch:` | `OnionUI/RetroArch-patch` `f9e959f7` `src/gfx/drivers/miyoomini/sdl_miyoomini_gfx.c` (function names and line numbers) |
| `GCC8:` | `gcc-mirror/gcc` `releases/gcc-8` at `eafe83f2`, `gcc/config/arm/arm.c`; or `gcc.gnu.org/onlinedocs/gcc-8.3.0/gcc/` |
| `pd:` / `px:` | `libretro/picodrive` at HEAD `1890c293` / pin `688c90d5`; `libretro/pcsx_rearmed` at HEAD `921faa09` / pin `aced3eb3` (same SHAs as the optimising note 1.1) |
| `QEMU:` | `qemu/qemu` at `3c061218` (master, 2026-12-01), docs and sources through the GitHub API |
| **secondary** | module vendors, community guides, forum posts, anything not from a kernel, SDK, Arm or core repository |

## Summary

1. **The SoC is a SigmaStar/MStar "infinity2m" part, in practice the SSD202D; the 354's exact part number is not established first-party.** Mainline Linux has `mstar-infinity2m-ssd202d-miyoo-mini.dts` (model "Miyoo Mini", two `arm,cortex-a7` cores, 128 MB at `0x20000000`), and the PLL formula the kernel documents (`432 MHz / reg * 16 * 524288`) is the one RetroArch-patch uses to overclock. That is the *Mini*, not the Miyoo Mini Plus; the device says only `SStar Soc` (inventory). One read-only command on the device settles it (section 1.1). No change to the plan.
2. **Nothing but the CPU is usable by a libretro core.** The SoC has a 2D blitter (`MI_GFX`), a scaler/rotator pipeline (`MI_DIVP`), H.264/H.265/JPEG decode and H.264/H.265/JPEG encode blocks, and a physical-address `MI_SYS_MemcpyPa`. No GPU or DSP appears in the DT, the headers or the vendor sheet. The RetroArch driver already uses the 2D engine for the last blit; the cores render in software into RAM, so there is nothing for PicoDrive or PCSX to offload. **No variant is added for acceleration hardware.**
3. **PicoDrive has no NEON code at all.** `HAVE_NEON = 1` and `BUILTIN_GPU = neon` are assigned in its `classic_armv7_a7` branch and never read (`pd: Makefile.libretro:354-355`, no other occurrence in either Makefile). Its ARM speed comes from Cyclone, DrZ80, the `*_arm.S` renderers/mixers and the SH2 and SVP dynarecs, which the optimising note already identified as the real difference. **PCSX ReARMed's NEON (GTE, GPU, colour-space) is already in the shipped binary** (`ELF:pcsx_rearmed_libretro.so`: `gte_neon.o`, `gpu_neon`, `cspace_neon.o`, `gteRTPS_neon`). So `BUILTIN_GPU=neon` and `HAVE_NEON_ASM` need no action; check, do not add.
4. **A rebuild at the shipped PicoDrive commit adds the SVP dynarec, and that dynarec had an arm32 crash fixed after the pin.** The shipped file has the SH2 dynarec and no SVP dynarec symbol (`ELF:picodrive_libretro.so`); the branch turns `use_svpdrc` on. libretro/picodrive issue 215 (closed): Virtua Racing crashes at the finish line on 32-bit ARM with the dynarec on, "old bug", fixed by `a80b0b42` "svp drc, fix crash in jump patch" (2023-04-11, in HEAD, after the pin of 2021-12-29). **Add a Virtua Racing finish-line run to the pre-screen for every non-HEAD ARM-asm variant.**
5. **Two compile flags in the upstream block are not "free speed" and one breaks on the shipped compiler.** The `classic_armv7_a7` blocks of both cores carry `-falign-functions=1 -falign-jumps=1 -falign-loops=1 -fno-unroll-loops` (size-oriented) on an in-order dual-issue core with a 32-byte instruction line (`TRM` 6.1). At HEAD, PCSX's block says `-flto=auto`, which GCC 8.3's manual does not list (first documented in GCC 10.1). Both are variant-level questions, not extra flags to stack; section 2.1.
6. **Cache parameters for GCC are not worth passing.** The A7's L1 (8 to 64 KB) and L2 (none to 1 MB) are chosen by the SoC maker and appear nowhere in `/proc/cpuinfo` (`TRM` 1.3, 6.1); GCC 8's `cortex-a7` tuning leaves the `l1-cache-*`/`l2-cache-size` params at their defaults (`GCC8: arm.c:2020`, prefetch `{0,-1,-1}`), and those params only steer prefetch/loop-interchange passes. Do not add them. Read the real sizes from the device only if a later ticket needs them.
7. **PCSX HEAD's threads are `auto`-on for the dynarec and the GPU, off for the SPU.** Defaults at `px: libretro_core_options.h`: `pcsx_rearmed_drc_thread=auto`, `pcsx_rearmed_gpu_thread_rendering=auto` ("auto enables it if at least 2 CPU cores are detected", `gpu_async.c:868-872`), `pcsx_rearmed_spu_thread=disabled`. Nothing in the core sets thread affinity. The plan's four HEAD variants should be: all default, `drc_thread=disabled`, `gpu_thread_rendering=disabled`, `spu_thread=enabled`, plus the "no threads" cell the driver asked for. Three busy threads on two cores, one of them RetroArch's main loop, may lose: **needs measuring**.
8. **Overclock headroom: the code caps at 2400 MHz, Onion's own hotkey caps the 354 at 1800, community says 1600 to 1800.** The PLL code writes no regulator (section 2.5). Keep the A/B at a fixed 1200 MHz as the CPU note 4.5 says; overclocking is a separate experiment, not a variant.
9. **Energy: a faster core can only save battery if the idle loop really sleeps, and a lower clock only saves much if the voltage drops with it.** In 4.9 an idle CPU without a cpuidle driver executes `wfi` (`linux:v4.9 kernel/sched/idle.c:90-96,154`, `arch/arm/mm/proc-v7.S:72-75`). The mainline DT lists the same 1.0 V for every OPP from 240 to 1200 MHz and no regulator; whether the vendor kernel or board changes voltage with frequency is **not established**. The honest lever is cycles per frame; the clock is the second experiment. The metric to take is per-core busy percentage under `performance`, not FPS (section 3).
10. **Off-device pre-screen is worth it, as a veto not a ranking.** qemu-user has a `cortex-a7` model; it can prove "starts, runs N frames, same frame hashes, savestates cross-load, no crash, glibc/GLIBCXX symbols fit, instruction count did not blow up". It cannot say anything about cycles, cache or NEON-versus-scalar cost. VmHWM must be read from the host side: qemu-user does not fake `/proc/self/status`. `davidgfnet/miniretro` is the existing headless runner that fits (section 4).
11. **Benchmark titles** (section 5): Virtua Racing (finish line and a full lap, SVP), Mortal Kombat II 32X (first stage), Sonic CD (special stage), Crash Team Racing, Jedi Power Battles. The evidence is thin: no core-repository source gives Mini/Mini Plus numbers; scenes are marked where they are mine.

---

## 1. The SoC and what it has

### 1.1 Identification

| Fact | Evidence |
|---|---|
| Mainline Linux has a board file for the **Miyoo Mini**: model "Miyoo Mini", `compatible = "miyoo,miyoo-mini", "mstar,infinity2m"`, includes `mstar-infinity2m-ssd202d.dtsi` | `linux:arch/arm/boot/dts/sigmastar/mstar-infinity2m-ssd202d-miyoo-mini.dts:8-12` (Daniel Palmer, 2021) |
| The `ssd202d` dtsi gives `memory` `reg = <0x20000000 0x8000000>` (128 MB) and includes `ssd20xd`, which enables the `ssd20xd` GPIO block and SMP controller | `linux:...sigmastar/mstar-infinity2m-ssd202d.dtsi`, `mstar-infinity2m-ssd20xd.dtsi` |
| CPU nodes: `arm,cortex-a7`, `cpu0`+`cpu1` (infinity2m adds `cpu1`), both on the single `cpupll`; OPP table is `opp-shared`, so one clock for both cores | `mstar-v7.dtsi` (`cpu0`), `mstar-infinity2m.dtsi` (`cpu1`), `mstar-infinity.dtsi:14` |
| The kernel's CPU PLL driver describes the register set "not documented outside of the messy vendor driver", and the formula `(432 MHz / reg) * 16 * 524288`; vendor values `400 MHz = 0x0067AE14 ... 1000 MHz = 0x002978d4`; "the PLL doesn't seem to be able to lock on frequencies lower than 220 MHz" | `linux:drivers/clk/mstar/clk-msc313-cpupll.c:11-40` |
| RetroArch-patch computes `lpf = (432000000 * 524288) / rate` with the same constant and programs the same PLL through `/dev/mem` | `RA-patch: set_cpuclock, :485-531` |
| The 354 reports `Hardware: SStar Soc (Flattened Device Tree)`, Cortex-A7 r0p5, 2 cores | `repo:docs/research/device-scan-2026-12-01/0-cpu-busybox.txt` |
| Module vendor: "SSD20X is a highly integrated SoC chip from Sigmastar ... (A7 dual core 1.2 GHz, integrates hardware h.264 / h.265 video decoder, built-in DDR, built-in 2d graphics engine ...)"; "Build-in 128MB DDR3-1600 (SSD202D)", "64MB DDR2-1333 (SSD201)" | **secondary**: Geniatech SoM20x spec, https://file.geniatech.com/thcdownloads/geniatech/specification/GTC(HF)-SPEC(EN)-SoM20x-20210301-PDD01.pdf |

Reading: the 354 is the same SoC family as the board the kernel names "Miyoo Mini" (same cores, same PLL, same `MI_*` ABI). That it is an **SSD202D** specifically on the 354 is **not established first-party**: the device exposes only "SStar Soc". The command that settles it, read-only, to run in a later device session: `cat /proc/device-tree/model /proc/device-tree/compatible; ls /sys/devices/system/cpu/cpu0/cache/ 2>&1` (the second part also answers the cache question below if the 4.9 vendor kernel exports it; otherwise `dmesg | grep -i 'cache\|l2'`).

### 1.2 CPU: Cortex-A7 r0p5

| Item | Finding | Source |
|---|---|---|
| Pipeline | "In-order pipeline with direct and indirect branch prediction"; dual issue exists and can be disabled (`ACTLR[28] DDI`, "Enables dual issue, this is the reset value"); GCC 8's `cortex-a7` tune sets issue rate 2 | `TRM` 1.3, 4.3 (ACTLR table); `GCC8: arm.c:2019` |
| Extensions | ARMv7-A with Virtualization, LPAE (40-bit PA), Generic Timer; hardware `SDIV`/`UDIV` in ARM and Thumb | `TRM` 1.2, 3.6, ID_ISAR0 (SDIV/UDIV in ARM and Thumb) |
| FPU/SIMD | Optional "VFPv4-D16 FPU or MPE with NEON"; the Mini Plus has the MPE (`neon vfpv4 vfpd32` in cpuinfo). The MPE implements Advanced SIMDv2 and VFPv4, with "fused multiply accumulate" (`MVFR1 A_SIMD FMAC = 0x1`), 32 D registers / 16 Q registers, half-precision conversion | `TRM` 1.3; `NEON-TRM` 1.1, MVFR1 |
| NEON datapath width | **Not established from Arm's text.** Neither manual states it. The common claim that A7 NEON is a 64-bit datapath (Q operations in two passes) is **secondary** and not re-checked. GCC 8 does not special-case it: `PREF_NEON_64_FALSE` (vectorise with Q registers) | `GCC8: arm.c:2026` |
| L1 | Instruction and data cache are **each configurable 8/16/32/64 KB**. I-side: 32-byte lines, 2-way, VIPT. D-side: **64-byte lines**, 4-way, PIPT, two 32-byte linefill buffers, 4-entry 64-bit merging store buffer, pseudo-random replacement | `TRM` 6.1 |
| L2 | Optional, **none/128/256/512/1024 KB**, 64-byte lines; associativity not read. The manual's default configuration is 32 KB + 32 KB + 256 KB: a reference configuration, not necessarily the SSD202D's | `TRM` 1.3 (configuration table), L2 feature list ("Supports 64-byte cache lines") |
| Actual L1/L2 sizes on this SoC | **Not established.** They are set when the SoC is built; `/proc/cpuinfo` does not carry them; the manual's `CCSIDR` is a privileged register | `TRM` 4.3.21 |
| Memory | 128 MB DDR3 in-package (secondary, vendor sheet). Bus width and **bandwidth are not established** | **secondary** |
| Erratum selected by the kernel for this platform | `ARM_ERRATA_814220`, `ARM_HEAVY_MB` | `linux:arch/arm/mach-mstar/Kconfig` (mentioned for completeness; not a build issue) |

### 1.3 Everything else the SDK exposes

All from the `MI_*` headers (`SDK:`); none says how fast it is.

| Block | What the header says | Usable by a libretro core? |
|---|---|---|
| **MI_GFX** 2D | `MI_GFX_BitBlit(src, srcRect, dst, dstRect, opt, &fence)`, `MI_GFX_QuickFill`, `MI_GFX_WaitAllDone`; formats `RGB565`, `ARGB8888`, `ABGR8888`, `YUV422`, I1..I8; options: colour key, DirectFB-style blend ops, mirror, rotate 0/90/180/270. Whether `BitBlit` scales when `srcRect` and `dstRect` differ is not stated in the header: **not established** | **Already used by the frontend**: after a CPU NEON scale into a GFX surface, `GFX_UpdateRect` blits to the framebuffer with rotation, and `MI_GFX_WaitAllDone` precedes the next frame (`RA-patch:949-953`). A core renders RGB565/XRGB into its own buffer and hands it to `retro_video_refresh`; libretro has no hook to ask the frontend to draw for it |
| **MI_DIVP** | Display-input video processor: `MI_DIVP_ChnAttr` with crop, scale, rotate, deinterlace (`MI_DIVP_DiType_e` 2D/3D) and temporal noise reduction levels, 6 channels | No: it is a video-pipeline stage fed from `MI_SYS` buffers |
| **MI_VDEC / MI_VENC** | decode `H264`, `H265`, `JPEG`; encode `H264E`, `H265E`, `JPEGE` | No: PS1 FMV (MDEC) and Mega-CD FMV are not H.264/JPEG streams; no mapping is documented. (The 3 libretro cores decode them in software) |
| **MI_SYS** memory | `MI_SYS_MemcpyPa(dstPhys, srcPhys, len)`, `MI_SYS_MemsetPa`, `MI_SYS_Mmap(phys, size, &va, bCache)`, `MI_SYS_FlushInvCache`, `MI_SYS_MMA_Alloc` from the media heap (21 MB, inventory) | Physical-address, media-heap-only. It is the only memcpy-like DMA call in the headers; whether it uses a BDMA engine or the CPU is **not established**. A core's heap is ordinary Linux memory, so there is no way to use it without copying into the media heap first, which defeats the purpose |
| GPU / DSP | none in the headers, the DT or the vendor sheet (which lists only "2D graphics engine") | n/a. "No 3D GPU" is a negative from absence of sources |

**Consequence for the plan:** none of this changes a build. The frontend's frame path costs CPU on the main thread (the NEON scale at `RA-patch:951`, then the blit), and it costs the same for every core variant; it only matters when comparing *absolute* busy percentages (section 3), not variants.

---

## 2. Does each technology change the rebuild and measurement plan?

### 2.1 Compiler flags beyond `-mcpu=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -marm -Ofast`

| Option | Finding | Verdict |
|---|---|---|
| `-mtune=cortex-a7` | Real: issue rate 2, `cortexa7_sched_reorder` pairs instructions for the in-order core (`GCC8: arm.c:2009-2030, 11540-11590`). The shipped PicoDrive is an **ARMv6** build (optimising note 1.1), so it was scheduled for another core; this is one of the few places a rebuild alone can matter | already in the branch (`-mtune=cortex-a7`); keep |
| `-march=armv7ve` | gives `sdiv`/`udiv` and the Virtualization extension instructions; already in the branch | keep |
| `-falign-functions=1 -falign-jumps=1 -falign-loops=1 -fno-unroll-loops` | present in **both** cores' `classic_armv7_a7` block (`pd: Makefile.libretro:347-348`; `px: Makefile.libretro:554-555`). They save size. With a 32-byte I-line and a dual-issue in-order front end, aligned hot loops matter on this core; I found no primary source quantifying it. Alignment does not change the instruction count, so the VM cannot see it | **needs measuring**, device only. One optional variant (`-falign-functions=16 -falign-loops=16`, `-funroll-loops` untouched), only after the four planned ones |
| `-Ofast` forced last | already in the plan (optimising note summary 1). For PCSX the pin and HEAD stay `-Ofast` (`px: Makefile:16-18`, `CFLAGS_OPT`); for PicoDrive the trailing `-O2`/`-O3` wins | keep as planned |
| `-flto=auto` (PCSX HEAD) | the HEAD block uses `-flto=auto` (`px: Makefile.libretro:552`); the pin used `-flto=4 -fwhole-program` (`px pin: :404`). GCC 8.3's manual documents `-flto[=n]` and `-flto=jobserver` and no `auto`; the GCC 10.1 manual adds "Use -flto=auto to use GNU make's job server, if available, or otherwise fall back to autodetection". What GCC 8.3 does with the word is **not established**: one `echo 'int main(){}' \| gcc -flto=auto -x c -` in the image answers it | **a build-time risk for the HEAD variant**: pass `-flto=4` explicitly if it errors |
| `--param l1-cache-size / l1-cache-line-size / l2-cache-size` | GCC 8's A7 tune leaves them unset (`{0,-1,-1}` = no prefetch slots); they only feed `-fprefetch-loop-arrays`, loop interchange and unroll-and-jam, none of which the hand-written dynarec cores' hot code depends on. L1/L2 sizes are not even known (1.2) | **do not add** |
| `-mvectorize-with-neon-double` / `-mneon-for-64bits` | `-mneon-for-64bits` exists in 8.3 ("Enables using Neon to handle scalar 64-bits operations", off by default); the other is not in the 8.3 manual. No primary evidence either helps an A7 | do not add |
| `-ffp-contract` / FMA | VFPv4 fused multiply-add exists (`NEON-TRM`); GCC contracts under `-Ofast`. Both cores are integer-dominated; PCSX's GTE is fixed-point | no action. Float determinism does not matter to the driver, so `-Ofast` is fine |

### 2.2 NEON and assembly paths inside the two cores

| Core | What exists (HEAD `pd:`/`px:` file lists) | Switch | In the shipped binary? |
|---|---|---|---|
| **PicoDrive** | **No NEON.** ARM assembly only: `cpu/DrZ80/drz80.S`, `pico/m68kif_cyclone.s` (+ Cyclone submodule), `pico/draw_arm.S`, `pico/draw2_arm.S`, `pico/32x/draw_arm.S`, `pico/32x/memory_arm.S`, `pico/memory_arm.S`, `pico/misc_arm.s`, `pico/cd/memory_arm.S`, `pico/cd/misc_arm.s`, `pico/sound/mix_arm.S`, `pico/sound/ym2612_arm.S`, `platform/common/arm_utils.s`, `pico/carthw/svp/stub_arm.S`; dynarecs `cpu/drc/emit_arm.c` for SH2 (`cpu/sh2/compiler.c`) and SVP (`pico/carthw/svp/compiler.c`). The pin and HEAD have the same assembly file set | `ARCH=arm` (from `$(CC) -dumpmachine`) gives `use_cyclone`, `use_drz80`, `use_sh2drc`, `use_svpdrc`, `asm_memory/render/ym2612/misc/cdmemory/mix/32xdraw/32xmemory ?= 1` (`pd: Makefile:90-103`); `NO_ARM_ASM=1` turns them off (`Makefile.libretro:632-645`). `HAVE_NEON`/`BUILTIN_GPU` are never read | **No** Cyclone, DrZ80, `asm_*`, **no SVP dynarec**; **yes** SH2 dynarec (`sh2_drc_*`) and `Cz80`/FAME C cores (`ELF:picodrive_libretro.so`). NEON appears only inside the bundled dr_flac (`drflac__...neon_32`) |
| **PCSX ReARMed** | NEON GTE `libpcsxcore/gte_neon.S`, `gte_nf_neon.S`; NEON GPU `plugins/gpu_neon/psx_gpu/psx_gpu_arm_neon.S` (+ C/SIMD path `psx_gpu_simd.c`); colour-space `frontend/cspace_neon.S`; scalers `libpicofe/arm/neon_scale2x.S`; libretro-common NEON audio conversion and sinc resampler | `HAVE_NEON_ASM` (adds the GTE, `cspace`, `psx_gpu_arm_neon`; `px: Makefile:113-115, 283-286, 366-367`), `BUILTIN_GPU=neon` (`:278-282`). HEAD also autodetects `HAVE_NEON_ASM` from `__ARM_NEON` via `include/arm_features.h` (`Makefile:694`) | **Yes**: `gte_neon.o`, `cspace_neon.o`, `gpu_neon`, `gteRTPS_neon`, `gteMVMVA_part_neon`, option strings for the NEON enhancement |

What it changes:
- **PicoDrive**: the entire expected gain (if any) is in assembly and dynarec, not in the compiler; the rebuild-at-pin variant adds the SVP dynarec (summary 4). Add to the pre-screen: `nm` shows `Cyclone`/`DrZ80`/`ssp` DRC symbols present in the variants that should have them, and the shipped-file baseline lacks them.
- **PCSX**: `-Ofast` on the C parts (dynarec glue, SPU, CD) is where compilers can matter; the NEON code is assembly and unaffected. Verify the rebuild keeps `gte_neon.o` and `gpu_neon` (a build that silently dropped `HAVE_NEON_ASM` would be far slower and would pass a "does it start" test). The VM pre-screen should `nm | grep -c neon` against the shipped baseline.

### 2.3 Offload to the 2D engine or DMA

No. A core writes pixels into a CPU buffer and returns them through `retro_video_refresh_t`; the frontend then scales and blits (`RA-patch:949-953`). There is no libretro interface for a core to ask for a hardware blit, `MI_SYS_MemcpyPa` is physical-address and media-heap-only (1.3), and both cores' frame cost is their renderer, not the copy. The only tunable on that path is RetroArch's scaler choice (`video_dingux_ipu_filter_type`, optimising note summary 6), which is common to all variants. **No change.**

### 2.4 Thread affinity and the second core

- Both cores run from one PLL; the DT has one shared OPP table and RetroArch-patch writes `policy0` only, so there is **one clock for both cores** (`linux: mstar-infinity.dtsi:14`; `RA-patch:534-575`).
- PCSX HEAD creates its threads through `pcsxr_sthread_create` and counts cores with `CORE_COUNT()` (`px: frontend/pcsxr-threads.c:120-123`); `grep` for `affinity`, `sched_`, `nice`, `prio` in `gpu_async.c`, `emu_if.c`, `pcsxr-threads.c` finds only the 3DS branch. The Linux scheduler places the threads.
- Pinning from outside would need `sched_setaffinity` in a wrapper: BusyBox here has `nice`, `renice`, `chrt`, `ionice` but **no `taskset`** (`repo:docs/research/device-scan-2026-12-01/0-cpu-busybox.txt` applet list). Not worth building before measuring. The thread variants are enough: with three busy threads (emulation, dynarec worker, GPU worker) plus audio, two cores can lose to one. PicoDrive is single-threaded (optimising note 2).
- The one useful knob is a decision, not a flag: for a threaded PCSX HEAD, read per-core busy percentages (`/proc/stat`, two samples 30 s apart) in each cell; a threaded cell that raises total busy time without raising speed is a loss for battery.

### 2.5 Overclock headroom

| Item | Finding | Source |
|---|---|---|
| What the code allows | any value 100 to 2400 MHz in `cpuclock.txt` puts the governor to `userspace`, writes `scaling_setspeed`, then programs the PLL directly; post-divider 2 for clocks of 800 MHz and above | `RA-patch:564-570, 485-531` |
| What it does not do | writes no regulator and no voltage; it bypasses the kernel's clk framework (the kernel driver and `/dev/mem` both write the same PLL) | `RA-patch:485-531`; `linux: clk-msc313-cpupll.c` |
| What the driver author says | "miyoomini becomes unstable beyond about 1700, mini+ becomes unstable beyond about 2000, but check for yourself as there may be individual differences"; on a hang the Mini's power button does not work and the battery must be removed; on the Miyoo Mini Plus hold the power button 6 s | `repo:static/build/RetroArch/RetroArch_Dingux_forMiyooMini.txt:100-104` |
| What Onion ships | the hotkey cap for the 354 is **1800 MHz** (min 500); Beetle PCE's launch script uses 1900 on the Miyoo Mini Plus | `repo:src/keymon/keymon.c:375-382`; optimising note section 5 |
| Mainline kernel OPPs | 240, 400, 600, 800, 1000, 1200 MHz, **all at 1.0 V** (`opp-microvolt = <1000000>`), `opp-shared`, no regulator node; the shipped firmware's table is 400 to 1200 (inventory) | `linux: mstar-infinity.dtsi:12-40`, `mstar-infinity2m.dtsi` |
| Community values | 1600 (Mini) / 1800 (Mini Plus) for PCSX ReARMed; "1300-1900 MHz" for the Miyoo Mini Plus with 1800 as a start, 1300-1700 for the Mini; drop by 100 on a crash | **secondary**: https://techtactician.com/miyoo-mini-simple-overclocking-guide-onion-os/ ; https://duckyobrien.com/2024/04/17/how-to-make-your-ps1-games-look-better-on-the-miyoo-mini-plus/ (as quoted by search; page not read in full); Onion docs say only "overclocking is also an excellent way to improve PCSX-ReARMed performances on most demanding games", https://onionui.github.io/docs/emulators/psx |

Plan: **do not overclock inside the variant comparison**; hold 1200 MHz (CPU note 4.5). If the best variant still misses full speed on a shortlist title, a second pass at 1500 and 1800 MHz on the device is cheap (one text file). The ceiling is device-specific and a hang needs a battery pull on a Mini; the Miyoo Mini Plus is the safer device, but an overclock can also produce wrong results before it hangs, so treat any frame-hash mismatch at an overclocked clock as a clock problem first.

---

## 3. Energy

What is established:

1. The Miyoo video driver puts the CPU in `performance` when the game starts and keeps it there (unless `cpuclock.txt` selects `userspace`); on quit it sets `ondemand` (`RA-patch:791, 548-575`; optimising note section 5). The kernel's definition: "performance sets the CPU statically to the highest frequency within the borders of scaling_min_freq and scaling_max_freq" (`linux:v4.9 Documentation/cpu-freq/governors.txt:84-89`). The driver first writes `scaling_min_freq = 0` (`:548`), so the floor is not an issue.
2. An idle CPU in 4.9 with no cpuidle driver calls `default_idle_call()` -> `arch_cpu_idle()` -> `cpu_do_idle()` -> `cpu_v7_do_idle`, which is `dsb; wfi` (`linux:v4.9 kernel/sched/idle.c:90-96, 154`; `arch/arm/kernel/process.c:67-74`; `arch/arm/mm/proc-v7.S:72-75`). If the vendor kernel has a cpuidle driver with deeper states, that is **not established** (read `/sys/devices/system/cpu/cpuidle/` on the device).
3. The frame loop blocks on audio (`oss`, blocking write, optimising note section 2) and on vsync when `GFX_BLOCKING` is set (`sdl_miyoomini_gfx_set_nonblock_state`). Whether those waits sleep (so idle runs) rather than spin is **not established**; that decides everything below.

What follows:

- **Yes, in principle: a faster core saves battery under `performance`**, because the same frame rate is held by the audio/vsync wait, so cycles saved become time in WFI instead of a lower clock (`ondemand` would lower the clock instead; `performance` cannot). The size of the saving is **needs measuring**: no source here gives the A7's active-versus-WFI power on this SoC.
- **Is lowering the clock via `cpuclock.txt` the real lever once a core is faster? Unsupported by anything I can cite.** In CMOS, dynamic energy per cycle scales with the square of the supply voltage; that is textbook, not from a source in this note. The only voltage evidence is the mainline DT's flat 1.0 V for every OPP and the absence of any regulator access in the driver code. If the vendor board really holds one voltage from 400 to 1200 MHz, a lower clock stretches active time and shortens idle time with about the same energy per frame, and saves little. If the vendor kernel scales voltage, it saves a lot. **Not established**; the measurement answers it.
- A faster core is also the precondition for the clock lever: once a core runs at, say, 55 % busy at 1200 MHz, a per-core `cpuclock.txt` below 1200 becomes a candidate (data change only), but only if the game still holds full speed; this is the "deficit" the CPU note 4.5 already warned about.

Measurement design (on the device, after the VM screen):

| Cell | Setting | What to record |
|---|---|---|
| A | `performance` (the default in-game), shipped core | per-core busy percentage over 60 s, same save state, brightness and volume fixed; battery percent per 30 min (cores note open question 6) |
| B | same, rebuilt core | same |
| C | best core, `cpuclock.txt` at 1000, 800 | same, plus whether `fps_show` stays at full speed and whether frames stutter |
| D | best core, `ondemand` | same; compare frame pacing |

Read the busy percentage, not FPS: the frame limiter hides speed differences, and busy percentage is where "faster" appears when the loop is paced.

---

## 4. Measuring off-device first

### 4.1 What a VM run can and cannot tell

The dev Mac cannot execute AArch32; the colima aarch64 VM can run armhf binaries only through qemu-user (TCG). QEMU has a model for the right core: `{ .name = "cortex-a7", .initfn = cortex_a7_initfn }`, with `V7VE`, `NEON`, VFPv4 `MVFR` values (`QEMU: target/arm/tcg/cpu32.c:389-420, 736`), so `qemu-arm -cpu cortex-a7` rejects nothing the device accepts.

| Measure off-device | Faithful? | How / why |
|---|---|---|
| Starts, loads content, runs N frames, no crash, exit code | **Yes** (with a time limit) | `dev-environment.md` records that an emulated ARM program that should die from a signal can hang at 0 % CPU instead; bound every run (`miniretro -t <seconds>`) |
| Output determinism: frame hash every K frames, audio hash | **Yes** for deterministic cores | integer renderers match bit for bit; `-Ofast` may change float paths, so a hash mismatch is a question, not a failure, for float code. PicoDrive/PCSX are integer-dominated |
| Savestate cross-compatibility (shipped to rebuilt, rebuilt to shipped, HEAD to pin) | **Yes** | `miniretro --dump-savestates-every` and `--load-savestate` (4.3). Layout compatibility between ARM-asm and C 68000/Z80 cores is **not established** and is exactly what this stage tests |
| Instruction counts | counts yes, speed **no** | `tests/tcg/plugins/insn.c` (`libinsn.so`): "cpu N insns / total insns" (`QEMU: docs/devel/tcg-plugins.rst:306-325`), run with `-plugin libinsn.so -d plugin`. Counts guest instructions, including the dynarec's generated code if QEMU executes it (**not established** for ari64 and the SH2 dynarec under qemu-user) |
| Instruction classes | **not for ARM32** | `contrib/plugins/howvec.c` has class tables for `aarch64`, `sparc`, `sparc64` only; any other target gets the default table (`QEMU: howvec.c:147-153`). `insn,match=<mnemonic>` counts by disassembly and can count `vld`/`vmla` for a NEON-share estimate; **needs checking** that it works for A32 in the installed QEMU |
| Peak memory | **only relative, from the host side** | qemu-user fakes `/proc/self/{maps,smaps,stat,auxv,cmdline}` and `/proc/cpuinfo` only on some targets, **not `status`** (`QEMU: linux-user/syscall.c:8852-8864`), so `VmHWM` read inside the guest is the host qemu process's, including its translation cache. Read `VmHWM` of the qemu pid from outside, subtract the same measurement of an empty armhf `main`, and compare variants against the shipped binary. Absolute RAM on the 103 MB device still needs the device |
| glibc/libstdc++ symbol versions, ABI | **Yes, no execution** | `readelf -A` (arch/FP/SIMD tags), `objdump -T`/`readelf --version-info` against glibc 2.28 and `libstdc++.so.6.0.25` (inventory); checks a `-static-libstdc++` build too |
| Which asm/NEON units linked in | **Yes, no execution** | `nm`/`strings` against the shipped baseline (2.2) |
| Cycle timing, frame rate, cache/TLB behaviour, NEON versus scalar cost, memory bandwidth, thermal, battery | **No** | TCG executes NEON through host helpers and one cost per instruction; its numbers have no relation to A7 cycles. QEMU's `cache` plugin models an L1/L2 of your choosing (`icachesize`, `dcachesize`, `dblksize`, `l2=on`, defaults 16384/64/8-way, `QEMU: docs/devel/tcg-plugins.rst`, "Cache Modelling") but with a cache whose size we do not know (1.2); do not use it to rank variants |

### 4.2 Pre-screen stage (proposal)

Run per variant, in the VM, before any device time:

1. **Static (seconds):** `readelf -A` says ARMv7 with VFPv4+NEON (not ARMv6/VFPv3-D16); `objdump -T` symbol versions are at most `GLIBC_2.28` and `GLIBCXX` of 6.0.25; `nm` contains the expected units (PicoDrive variants with ARM asm: Cyclone and DrZ80 symbols, `sh2_drc_*`, an SVP DRC symbol; PCSX: `gte_neon`, `gpu_neon`, `cspace_neon`, `ari64_*`); `size` and file size. **Veto** on any miss.
2. **Smoke (minutes):** `qemu-arm -cpu cortex-a7 -L <sysroot-with-glibc-2.28> miniretro -c core -r content -f 600 -t 300`. Exit 0 and a frame on screen.
3. **Equivalence (minutes):** `--dump-frames-every 60` hashes and an audio hash against the shipped baseline, same content, same options (`--envvar key=value` sets core options, e.g. `pcsx_rearmed_drc_thread=disabled`). Differences are listed, not auto-vetoed; look at the frames.
4. **Savestate cross-load:** dump at frame 300 with the shipped core, load in the rebuilt, advance 120 frames, compare to continuing the shipped one; and the reverse.
5. **Crash scenes:** the Virtua Racing finish line (summary 4) for every PicoDrive variant with a dynarec; one SMC-heavy PS1 game for PCSX variants (section 5).
6. **Counts:** `libinsn` totals for 600 frames; rule: **veto only if a variant executes far more instructions than the shipped build** (say over 10 %), never rank by it. NEON variants execute fewer instructions that can be slower; instruction count is not speed.
7. **Memory delta:** host-side `VmHWM` minus empty-run baseline; veto a variant that exceeds the shipped build by more than a few MB (the device has 103 MB, `device-inventory.md`).

What survives goes to the device with the order and settings of the CPU note 4.

### 4.3 A headless runner: needed, and one exists

- RetroArch with null drivers: `--max-frames=N` exists (`libretro/RetroArch` v1.22.2 `retroarch.c:6679, 7004`), and `--max-frames-ss`/`--max-frames-ss-path` take a screenshot at the end. A null video driver cannot read a frame back, so a screenshot run needs a real driver; building RetroArch for armhf just for this is heavy, and the video driver, the Miyoo input and the savestate paths are not what is being tested.
- **`davidgfnet/miniretro`** (`bf278c52`, 2023-09-08, "a small ... CLI libretro frontend ... for automated testing of libretro cores", Linux, POSIX, not licensed in the GitHub metadata, so ask before copying code into the repo): runs `-c core.so -r rom -f frames`, `--dump-frames-every`, `--dump-video`, `--dump-audio`, `--dump-savestates-every`, `--load-savestate`, `-i` input commands, `-t` timeout, `--envvar key=value` for core options, and its README documents cross-building it for ARM and running it under `qemu-arm -L sysroot` through `regression.py --driver`. The environment callbacks it implements are few (pixel format, `GET_VARIABLE`, directories, log, message-interface version); the cores here use only those plus options V2, which `GET_VARIABLE` still serves. **Needs checking** with a first run that both cores accept it (PCSX wants a BIOS or uses HLE).
- A hand-written frontend (the libretro docs list minimal reference ones) is the fallback; I would not start there.

The sysroot has to provide glibc 2.28 and the same `libstdc++`/`libgcc` as the device. The Onion toolchain image has it, but is `linux/amd64` and emulated on the Mac (`docs/agents/dev-environment.md`), so the VM pre-screen should take the sysroot out of the image once, or use a Debian 10 (glibc 2.28) armhf root; Debian's release is a fact I did not re-verify here.

---

## 5. Benchmark content

Evidence is poor. No core repository issue gives Mini or Mini Plus frame rates. What exists: three PicoDrive issues about the exact code paths in question, one PCSX issue on game-time slowdown, and Onion's own PS1 page. Everything about Miyoo specifically is **secondary** and thin.

| Source | What it says | Label |
|---|---|---|
| libretro/picodrive issue 215, https://github.com/libretro/picodrive/issues/215 | Virtua Racing (MD) "crashes consistently at the finish line of a race" on 32-bit ARM (RG35xx; also FunKey S, "old bug, happened on 1.98 not 1.93"), no crash with the dynarec off; fixed by `a80b0b42` | core repository |
| libretro/picodrive issue 229 | Virtua Racing Deluxe (Japan), 32X, hangs in the ranking table of attract mode after about 20 s with the dynarec on; USA version not affected | core repository |
| libretro/picodrive issue 208 (open) | Primal Rage and Mortal Kombat 2 (32X) "run very slow", MK2 "noticeably slower" in the first location (the Dead Pool stage), Primal Rage when the dinosaurs jump; the maintainer ties the slowdown to bus-timing emulation, and "lowering the CPU frequency is obviously improving the emulation speed". The reporter is on an i7, not ARM | core repository; not a handheld |
| libretro/picodrive issue 237 | Virtua Fighter 32X softlocks on the first stage on 32-bit ARM and on a Pi 4 | core repository; a correctness case |
| libretro/pcsx_rearmed issue 142, https://github.com/libretro/pcsx_rearmed/issues/142 | Crash Team Racing and Spyro: Year of the Dragon (Pi 3) and Ridge Racer Turbo/Revolution/Rage Racer: counter says 60 fps, game logic runs slow; fixed by the PSX CPU clock option at 100 instead of 57 (the option exists, `pcsx_rearmed_psxclock`) | core repository; a game-time slowdown, not a host one |
| https://onionui.github.io/docs/emulators/psx | "Looney Tunes Sheep Rider, Jedi Power Battles, and 2xtreme/espn extreme games" need `SMC Checks` disabled "or games will eventually slow down and crash" (`pcsx_rearmed_nosmccheck`) | Onion docs (the project's own, not measured) |
| https://github.com/TriForceX/MiyooCFW/discussions/271 | a user saw the RetroArch PicoDrive core "lose some frames here and there, averaging about 55 fps in Sonic 3" on an original Miyoo (ARM926, a different SoC) | **secondary**, wrong device |
| https://github.com/bubble2k16/emus3ds/blob/master/readme-picodrive.md | 32X "only at a reasonable speed on a New 3DS"; Sega CD "a little slower" on an Old 3DS | **secondary**, wrong device |

Shortlist (scene proposals marked *mine* are not sourced; fix them with a save state, then reuse across variants):

| # | Title | Core / path | Scene | Why |
|---|---|---|---|---|
| 1 | **Virtua Racing** (MD, SVP) | PicoDrive SVP dynarec (absent in the shipped build, present in the rebuilds) | a full lap with a frame-by-frame save state at the start line, then drive to the finish (issue 215). Race start with the maximum number of cars on screen is *mine* | the heaviest MD load (SVP DSP emulation) and the one title where the rebuild adds an unfixed-at-the-pin dynarec; doubles as the crash test |
| 2 | **Mortal Kombat II** (32X) | PicoDrive SH2 dynarec (present in both) | first fight, Dead Pool stage (issue 208); *mine*: a long attract sequence for the equivalence hashes | a heavy 32X title with a reported scene; the 32X load is two SH2 dynarecs plus the PWM/mixer |
| 3 | **Sonic CD** (Mega-CD) | PicoDrive CD path, scaling/rotation, CDDA; `asm_cdmemory` | the special stage (scaling floor); *mine*, backed only by the 3DS readme (which says Sonic CD's 2D levels needed frame drops on an Old 3DS) | the most common demanding Mega-CD title; tests the `cd/*_arm` code, PCM mixing and CD-DA together |
| 4 | **Crash Team Racing** (PS1) | PCSX ReARMed, dynarec + GPU (NEON), `psxclock` default | a four-lap race from a save state at the start grid (issue 142 names the game; the scene is *mine*) | the issue's own slowdown title, polygon- and sound-heavy; exercises GTE, GPU and SPU threads |
| 5 | **Jedi Power Battles** (PS1) | PCSX ReARMed dynarec invalidation (`nosmccheck`) | the first level for three minutes with default options, then again with `Disable SMC Checks` on | Onion's own docs say it "eventually slows down and crashes" with SMC checks on: a CPU-bound dynarec case independent of the GPU. The documented crash makes it a veto case too |

Not on the list because no source supports it here: Virtua Fighter 32X (issue 237 is a softlock), Doom 32X, Night Trap, any FMV-heavy PS1 title (MDEC runs in software; unmeasured).

---

## 6. What is not established

| Item | How to settle |
|---|---|
| The 354's exact SoC part number | `cat /proc/device-tree/model /proc/device-tree/compatible` on the device |
| L1/L2 sizes of this SoC | `ls /sys/devices/system/cpu/cpu0/cache/*/size` if 4.9 exports it; otherwise the vendor datasheet, not found |
| NEON datapath width on A7 | Arm's Cortex-A7 Software Optimisation Guide (not found in public); or a one-loop microbenchmark on the device |
| Whether `-flto=auto` is accepted by the image's GCC 8.3 | one compile line in the image |
| Whether `libinsn.so` is built in the QEMU the VM will have, and whether `insn,match=` works for A32 | a first run in the VM |
| Whether the ari64 and SH2/SVP dynarecs run under qemu-user | the smoke run (4.2 step 2) |
| Vendor kernel cpuidle states; voltage versus frequency | `/sys/devices/system/cpu/cpuidle/`, and a power measurement; no source here |
| Whether the frame loop sleeps or spins while waiting for audio/vsync | per-core busy percentage in a paced game (section 3) |
| Savestate compatibility between C and ARM-asm PicoDrive builds, and between the PCSX pin and HEAD | the savestate cross-load stage (4.2 step 4) |
| Memory bandwidth, `MI_SYS_MemcpyPa` implementation | none needed for the plan |
