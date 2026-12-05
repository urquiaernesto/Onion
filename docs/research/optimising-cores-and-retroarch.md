# Optimising the cores and RetroArch for the Miyoo Mini Plus's Cortex-A7

Researched 2026-12-01 on the `integration/wave-1` tree, for the Mini Plus (model 354). Builds on three notes in this folder and does not repeat them:

- `compiling-for-the-miyoo-mini-plus-cpu.md` ("CPU note"): the processor, the GCC and rustc options, the build attributes of all 110 cores, how RetroArch and the Ports are built.
- `miyoo-mini-plus-cores-memory-versions.md` ("cores note"): default core per system, memory, processes, RetroArch version.
- `device-inventory.md` ("inventory"): what the device holds (glibc 2.28, `libstdc++.so.6.0.25`, kernel 4.9.84, 103 MB RAM).

Nothing was built, nothing was run on the device, no Docker was started. The full 110-row table is `docs/research/optimising-cores-and-retroarch.csv` (next to this note); the default cores are in section 1.

## Source key

| Tag | Meaning |
|---|---|
| `repo:path:line` | a file of this repository |
| `ELF:<file>` | read from the binary `static/build/RetroArch/.retroarch/cores/<file>` with Python's standard library (build attributes), `strings` and `nm` |
| `pin:<core> <path>:<line>` | the core's Makefile **at the commit the shipped binary reports** (a hash string inside the `.so`, listed in section 1.1), read through the GitHub API on 2026-12-01 |
| `head:<core> <path>:<line>` | the same file at the branch HEAD on 2026-12-01 (SHAs in section 1.1); used where the binary reports no commit |
| `recipe:` | `libretro/libretro-super` `recipes/linux/cores-linux-arm7neonhf` (repository, branch, makefile and sub-directory per core) at master 2026-11-27, and `rules.d/core-rules.sh` |
| `RA-patch:` | `OnionUI/RetroArch-patch` at `f9e959f7` (the commit the fork pins, `repo:.gitmodules`) |
| `GCC8.3:<option>` | `gcc.gnu.org/onlinedocs/gcc-8.3.0/gcc/` (Optimize, ARM, Instrumentation, Code-Gen, Link options), read 2026-12-01 |
| `libstdc++ ABI` | `gcc.gnu.org/onlinedocs/libstdc++/manual/abi.html` |

URL form for a pinned line: `https://github.com/<owner>/<repo>/blob/<sha>/<path>#L<line>`; the owner/repo is in the CSV column `upstream_repo`, the sha in 1.1.

## Summary

What is worth doing, in order, and what is not.

1. **Fix the recipe before rebuilding anything.** Every default core's upstream `classic_armv7_a7` branch starts with `-Ofast ...`, but the same Makefile appends a generic `-O2` (or `-O3`) *after* the platform block. The GCC manual says "If you use multiple -O options, with or without level numbers, the last such option is the one that is effective" (`GCC8.3:Optimize Options`). Of the 77 core Makefiles that have the `classic_armv7_a7` branch, 55 end in `-O2`, 20 in `-O3` and only two stay `-Ofast` (`pcsx_rearmed`, `snes9x2002`) (`optimising-cores-and-retroarch.csv`, column `last_O_flag_in_makefile`; sweep of the Makefile text, not a build log). At `-O2` GCC 8.3 does not auto-vectorise (`-ftree-vectorize` is on "by default at -O3", `GCC8.3:-ftree-vectorize`), so the NEON the branch enables is not used by the compiler. The first build ticket therefore has to decide the optimisation level explicitly and print the real compile line (section 5.2). Whether `-ffast-math` stays on when `-Ofast` is followed by `-O2` is **not established** (needs one command in the image, 5.1).
2. **PicoDrive is the one default core where the upstream branch adds code the shipped binary does not have.** The shipped `picodrive_libretro.so` (ARMv6, Raspbian GCC 8.3) contains the C 68000 core (`PicoCpuFS68k`), the C Z80 (`Cz80_*`) and the SH2 dynarec (`sh2_drc_*`), and no Cyclone (ARM-assembly 68000), no DrZ80 and no `asm_*` symbols (`ELF:picodrive_libretro.so`, `nm`). With `ARCH=arm` and `NO_ARM_ASM` unset, which is what the `classic_armv7_a7` branch gives, the Makefile turns on Cyclone, DrZ80 and the ARM-assembly renderer, mixer, YM2612 and memory routines (`pin:picodrive Makefile:61-74`, `Makefile.libretro:344-372, 640`). PicoDrive is the default for five systems (Mega Drive, Master System, Game Gear, 32X, Mega-CD). This is a change of code, not of compiler options, and the most likely one to matter among the defaults. How much: **needs measuring**. Cyclone is a git submodule and needs a host compiler during the build (`.gitmodules`, `Makefile:5-6`), so it is also the riskiest build.
3. **Rebuild the cores whose hot path is C compiled by GCC and whose shipped file is not A7:** Gambatte, MAME 2003-Plus, Beetle Supafaust, Beetle PCE FAST/SuperGrafx, the FBA 2012 cores (CPS1, CPS2; Neo Geo and CPS3 are already NEON-v1 builds), mGBA, Snes9x. 50 of the 110 files are ARMv7 with VFPv3-D16 and no NEON and 18 are ARMv6 (CPU note 2.2; recounted from the binaries here, same numbers). No primary source gives a speed-up for any of them; every claim of gain is **needs measuring**.
4. **Leave alone, or treat as a version question, not a compiler question:** gpSP (the shipped file is `6250979` of 2025-11-23, upstream HEAD is 2026-09-19; the hot path is the ARM dynarec in `arm_stub.S` and generated code, which GCC does not compile), PCSX ReARMed (already VFPv4+NEON; the shipped `r23l aced3eb` is from 2022-12-11, and upstream HEAD builds threaded GPU/SPU/dynarec by default, `head:pcsx_rearmed Makefile.libretro:7-11`, which would use the second core: a version bump, not a rebuild) and FCEUmm (already VFPv4+NEON).
5. **Several "ARM" switches in upstream Makefiles do nothing.** `HAVE_NEON`, `BUILTIN_GPU = neon` and `USE_DYNAREC = 1` are assigned and never read in the four FBA 2012 makefiles and `HAVE_NEON`/`USE_DYNAREC` in FCEUmm (`grep` counts: each name occurs once, at its assignment). Do not credit a rebuild with a dynarec or NEON path that the code does not have.
6. **The runtime settings are mostly already on the cheap side.** Onion ships `audio_resampler = "nearest"`, rewind, run-ahead, threaded video, shaders and widgets off (`repo:static/configs/RetroArch/.retroarch/retroarch.cfg`), the NEON scalers of the Miyoo video driver are selected by the shipped default (`video_dingux_ipu_filter_type = "0"` is BICUBIC, which takes the NEON path, `RA-patch:src/gfx/drivers/miyoomini/sdl_miyoomini_gfx.c:738-768`), and the driver sets the CPU governor to `performance` for the whole game (`:791`), not `ondemand`. The accuracy-for-speed settings Onion leaves on the expensive side are core options in `static/configs/Saves/CurrentProfile/config/*/*.opt` (section 4.4).
7. **Not worth doing:** rebuilding RetroArch (already `-Ofast -flto`, A7 flags, NEON video scalers); a newer GCC as a first step (what it buys is not established, 3.5); thumb mode, `-fno-plt`, `-funroll-loops` and PGO as first experiments (3.6, 3.8). Rebuilding the unknown-origin `km_*` cores and `mba_mini` (no repository could be confirmed).

---

## 1. The cores

### 1.1 What the shipped binaries say about themselves

The CPU note says no commit is recorded in any binary. That is wrong for 49 of the 110: the libretro `retro_get_system_info` version string embeds `GIT_VERSION`, which `strings` shows (`<version> <short hash>`). I resolved each hash on GitHub; the commit date is the committer date. The CSV carries the string (`binary_version_string`) and the date (`commit_date`) for every core where one was found (60 strings, 49 resolved).

Cross-check: gpSP reports `v1.1.0-6250979`; the git log of this repository says "At commit libretro/gpsp@6250979f" (`970aaef0`, CPU note 2.2). The same check was not possible for the others.

One anomaly: `handy`, `o2em`, `opera`, `potator`, `prosystem` and `mrboom` all report the same hash `051ca53a` after their own version number. A hash shared by six unrelated repositories cannot be a commit of each; I read it as the builder's own tree. Those six have no recoverable commit.

Default cores (pinned = the commit the binary reports):

| Core | Hash in the binary | Date | Full SHA used for `pin:` | HEAD 2026-12-01 (`head:`) |
|---|---|---|---|---|
| gambatte | `04e73b8` | 2023-04-12 | `04e73b8215601b61fd414c66ab20db5a99d65001` | `b14881d` (2026-11-27) |
| gpsp | `6250979` | 2025-11-23 | `6250979f01db3f9ee5ebca179316e1319f017b48` | `5819380` (2026-09-19; the pin is 10 months older) |
| fceumm | `f52037a` | 2022-03-07 | `f52037ad7a558d1e8765d448a34d85569e4ca822` | `fb919fb` (2026-11-22) |
| mednafen_supafaust | `75c658c` | 2022-12-12 | `75c658cce454e58ae04ea252f53a31c60d61548e` | `642d1d1` (2026-08-23) |
| picodrive | `688c90d5` (`1.99-688c90d5`) | 2021-12-29 | `688c90d5bd017d21b9bcee99a4aa83c5224711a0` | `1890c29` (2026-09-26) |
| mednafen_pce_fast | `eb57e0c` | 2021-12-15 | `eb57e0c21f082de9f0ba86f26b3c716a2ed18b14` | `2e08e70` (2026-11-27) |
| mednafen_supergrafx | `18eac95` | 2021-12-11 | `18eac95f2cd29360d05d4adbb9f63d4852ca3413` | `9c11dcd` (2026-10-06) |
| pcsx_rearmed | `r23l aced3eb` | 2022-12-11 | `aced3eb3fcaa0fe13c44c4dd196cdab42555fd98` | `921faa0` (2026-12-01) |
| mame2003_plus | `4bdef31` | 2022-11-01 | `4bdef315910ab4e1c547a19e1efa04ef0f655ef9` | `86b12a8` (2026-11-30) |
| mgba | `0.10-dev ec5ecb26d` | 2022-10-25 | `ec5ecb26deba8d7ac830fc66ade9fac0eeaeb4ae` | `7a12d6d` (2026-09-17; the HEAD has no Makefile, it moved to CMake) |
| snes9x | `bc3bbb2` | 2022-12-26 | `bc3bbb28c1723742d102c867e264574915d7c8ef` | `204ea1c` (2026-11-17) |
| fbalpha2012 (RApp arcade) | `e0c7990` | 2020-10-09 | `e0c7990dd24f4c60324843b095566d0ac0d1a015` | not compared |
| fbalpha2012_cps1 / cps2 / cps3 / neogeo | none in the binary | - | HEAD used: `5542c18`, `e3f3ae4`, `57f8015`, `e092097` (all 2026-07-28) | the same |

The repositories of `fbalpha2012_*` are dormant, so the Makefile at HEAD is a reasonable stand-in for the shipped one, but it is not a pin: **not established** that the shipped files were built from it.

### 1.2 Cross-cutting findings from reading the Makefiles

1. **The trailing `-O2`/`-O3` overrides the platform block's `-Ofast`** (summary 1). Examples of the pattern: `pin:gambatte Makefile.libretro:125` (`-Ofast`) then `:670` (`-O2 -DNDEBUG`); `pin:fceumm Makefile.libretro:348-362` then `:718`; `pin:mednafen_supafaust Makefile:47-58` then `:296`; `pin:mednafen_pce_fast Makefile:111` then `:651`; `pin:snes9x Makefile:166` then `:627-628` (`-O3`); `pin:picodrive Makefile.libretro:344` then `:712` (`-O2`) or `:715` (`-O3`); `pin:gpsp Makefile:317` then `:553` (`OPTIMIZE := -O3 -DNDEBUG`, which is put after `CFLAGS` on every compile line, `:636-645`); `pin:mame2003_plus Makefile:254` then `:826`; `head:fbalpha2012_neogeo makefile.libretro:222` then `:521`. `pcsx_rearmed` is the exception: `CFLAGS += -Wall -Iinclude -ffast-math` is unconditional (`pin:pcsx_rearmed Makefile:5`), so fast-math is on whatever the level.
2. **The branch's size-oriented flags**: `-fno-unroll-loops -falign-functions=1 -falign-jumps=1 -falign-loops=1 -fmerge-all-constants -fno-unwind-tables -fno-asynchronous-unwind-tables -fno-ident` are the same block in every core (it was written for the NES/SNES Classic, "NESC, SNESC, C64 mini", whose comment is in every Makefile). They favour code size over speed. Nothing in the repository measures them on this device.
3. **`-flto=4 -fwhole-program -fuse-linker-plugin`** is in the branch. The GCC manual says of `-fwhole-program`: "This option should not be used in combination with -flto. Instead relying on a linker plugin should provide safer and more precise information" (`GCC8.3:-fwhole-program`). It works in the shipped upstream recipe; it is a thing to drop first if a build fails to link or a symbol disappears.
4. **`CXXFLAGS += $(CFLAGS)` is executed before `-march=armv7ve` is appended to `CFLAGS`** in the branch (`pin:gambatte Makefile.libretro:133` vs `:138`; same in supafaust `:58-64`, picodrive, mame2003_plus, mgba). If `CXXFLAGS` is a recursive variable (GNU make: `+=` on an undefined variable creates one) the later addition is still seen; if the build passes `CXXFLAGS=` on the command line or defines it with `:=` first, C++ files lose `-march=armv7ve` and the hardware divide with it. The first build must print the C++ compile line (5.2).
5. **Inert variables**, see summary 5. For FBA 2012 the 68000 core is the C Musashi code generated by `m68kmake`, with `a68k` assembly only for x86 and MIPS (`head:fbalpha2012_neogeo makefile.libretro:387-396, 433`; tree listing `src/cpu/a68k/mips/a68k.s`).
6. **`platform=miyoo` is the original Miyoo** (CPU note 2.4). `fake08` also has a `platform=miyoomini` (`head:fake08 platform/libretro/Makefile:117-123`, `-march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4`), and gpSP has one (`pin:gpsp Makefile:504-535`, `_plus_libretro.so`); the shipped `fake08` is already an A7 build (`ELF:fake08_libretro.so`).
7. **FMA and fast-math can change results.** `-mfpu=neon-vfpv4` gives the compiler fused multiply-add; `-ffp-contract=fast` is GCC's default ("The default is -ffp-contract=fast", `GCC8.3:-ffp-contract`), so an A7 build contracts `a*b+c` where the VFPv3-D16 build did not. Two of the cores' own Makefiles take a position:
   - `head:mame2003_plus Makefile:845-852`: `-ffp-contract=off`, comment "no fused multiply-add: a*b+c rounded once (FMA) on AArch64, ARMv7 VFPv4 and PowerPC gives other results than x86 ... (netplay between them, save states and RunAhead)". The pinned commit `4bdef31` does not have this line.
   - `head:virtualjaguar Makefile:85-118`: `OPT_LEVEL := -Ofast -fno-fast-math` for `classic_armv7_a7`, with the argument that `-ffast-math` is "a latent determinism hazard" for run-ahead, netplay and savestates and was "measured at ~0%" because the hot loops are integer.
   - Others: `head:fbneo Makefile:647` adds `-ffloat-store`; `head:ecwolf Makefile:476` adds `-fno-unsafe-math-optimizations`; `head:chailove Makefile.libretro:730` compiles the sinc resampler with `-fno-fast-math`.
   Onion turns run-ahead and rewind off, but netplay is part of the tree (`repo:static/build/.tmp_update/script/netplay`), so the determinism argument applies to a rebuilt core against the shipped one used by the other player. **Needs a decision**; the safe default is `-O3 -ffp-contract=off` without `-ffast-math` for the cores with float in their timing or audio path.
8. **Library needs.** From the version-needs strings of the 110 files, no shipped binary asks for more than `GLIBC_2.28` (3 files) or `GLIBCXX_3.4.22` (`km_duckswanstation_xtreme_amped`, `neocd`); the device has glibc 2.28 and `libstdc++.so.6.0.25` (inventory), which the libstdc++ manual gives for GCC 8.1.0 (`libstdc++ ABI`: "GCC 8.1.0: libstdc++.so.6.0.25"). A rebuilt core must stay within that (section 3.5).

### 1.3 Default cores, one row each

"Default" = the core launched by a package under `static/packages/Emu/` (CPU note 2.2 and cores note 1.1). Class = what the shipped file was built for (`ELF`).

| Core (systems) | Shipped file | Upstream branch that fits, flags, makefile | Switches that matter on ARM and what the shipped file has | What a rebuild changes (from sources) | Wave |
|---|---|---|---|---|---|
| **gambatte** (GB, GBC) | `04e73b8`, v7 VFPv3-D16, no NEON, Debian 8.3.0-2 | `classic_armv7_a7` (`pin:gambatte Makefile.libretro:121-143`): `-Ofast -flto=4 -fwhole-program ... -marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard`, `-march=armv7ve`, `-static-libgcc -static-libstdc++`; effective `-O2` (`:670`) | no dynarec or assembly. `VIDEO_RGB565 = 1` (`:3`): 16-bit output already the default. Onion sets `gambatte_audio_resampler = "sinc"` (`blipper_new(32, ...)` 32-tap, `pin:gambatte libgambatte/libretro/libretro.cpp:271-278`) where the cheaper option is the Cosine one (`CC_init`) | instruction set only (VFPv4, ARMv7VE divide, scheduling for the A7); the C++ is a state-machine interpreter. The gain is **needs measuring**; the cores note says Gambatte is not slow here | 1 |
| **gpsp** (GBA) | `6250979` (2025-11-23), v7 VFPv3-D16, no NEON, Debian 8.3.0-2 | `classic_armv7_a7` (`pin:gpsp Makefile:313-340`), `HAVE_DYNAREC = 1`, `MMAP_JIT_CACHE = 1`, `CPU_ARCH := arm`; effective `-O3` (`:553`). `platform=miyoomini` (`:504-535`) adds `HAVE_NEON = 1`, builds `gpsp_plus_libretro.so` | the dynarec (`arm_stub.S`) is in the shipped file (`ELF`: `translate_block_arm`, `execute_arm_translate`, `arm_stub.o`). **No NEON source exists in the repository** (tree listing; `video.cc` and `gba_memory.c` contain no `neon`), so `HAVE_NEON = 1` is a flag nothing reads. `OVERCLOCK_60FPS` exists (`:2`, `:588`) | only the C around the dynarec (video, sound, memory) is recompiled; the generated code is not. Little, **needs measuring** | 2 |
| **fceumm** (NES, FDS) | `f52037a` (2022-03-07, "Merge pull request #507 from jSTE0/miyoo-target"), VFPv4 + NEON v2 + divide, Ubuntu/Linaro 7.5.0 | `classic_armv7_a7` (`pin:fceumm Makefile.libretro:348-370`); effective `-O2` (`:718`) | `HAVE_NEON` and `USE_DYNAREC` assigned (`:363-366`), never read. Onion sets `fceumm_overclocking = "2x-Postrender"` (`repo:.../FCEUmm/FCEUmm.opt`) which emulates extra scanlines, and `fceumm_sndquality = "Low"` | the shipped file already has the A7 attributes; the gap is `-O` level and GCC 7.5 vs 8.3 | 2 |
| **mednafen_supafaust** (SNES) | `75c658c`, v7 VFPv3-D16, no NEON, Debian 8.3.0-2 | `classic_armv7_a7` (`pin:... Makefile:47-70`), `HAVE_NEON = 1`, `ARCH = arm`; effective `-O2` (`:296`) | a **multi-threaded PPU renderer** (`Makefile.common:43-44` `ppu_mt.cpp`, `ppu_mtrender.cpp`; `pthread_create` in the shipped file). Onion's options select it: `supafaust_renderer = "mt"`, `supafaust_thread_affinity_emu = "0x2"`, `supafaust_thread_affinity_ppu = "0x1"` (`repo:.../Supafaust/Supafaust.opt`): the two threads run on the two A7 cores. `supafaust_h_filter = "phr256blend_auto512"` | the C++ is the core's own; whether it has NEON paths: `HAVE_NEON` is set but its use was not read | 1 |
| **picodrive** (MD, MS, GG, 32X, Sega CD) | `1.99-688c90d5`, **ARMv6**, VFPv3+NEON v1 attributes, Raspbian 8.3.0-6 | `classic_armv7_a7` (`pin:picodrive Makefile.libretro:344-372`): `-Ofast -flto=4 -fuse-linker-plugin ...`, no `-fwhole-program`; effective `-O2` or `-O3` (`:712/:715`) | `ARCH = $(CC -dumpmachine)` = `arm` (`:674`) so `use_cyclone ?= 1`, `use_drz80 ?= 1`, `use_sh2drc ?= 1`, `use_svpdrc ?= 1`, `asm_memory/render/ym2612/misc/cdmemory/mix/32xdraw/32xmemory ?= 1` (`Makefile:61-74`); `NO_ARM_ASM=1` turns all of them off (`Makefile.libretro:640-650`) and is **not** set in the A7 branch. **Shipped file: FAME/C + Cz80 + sh2 DRC, none of the assembly** (`ELF`). Onion: `picodrive_drc = enabled`, `picodrive_renderer = "good"`, `picodrive_sound_rate = 44100` (`repo:.../PicoDrive/PicoDrive.opt`) | ARM-assembly 68000, Z80, renderer and mixer replace C. Largest structural change among the defaults. Cyclone is a submodule (`cpu/cyclone`, `.gitmodules`) | 1 (own acceptance test) |
| **mednafen_pce_fast** (PCE, PCE-CD), **mednafen_supergrafx** (SGX) | `eb57e0c` / `18eac95`, **ARMv6** VFPv2, Raspbian 8.3.0-6 | `classic_armv7_a7` (`pin:mednafen_pce_fast Makefile:111-136`, `pin:mednafen_supergrafx Makefile:100`), `-DARM`, `FRONTEND_SUPPORTS_RGB565 = 1` (`:2`); effective `-O2` (`:651`) | C only; 16-bit output; `pce_fast_frameskip`/`pce_ocmultiplier` options (Onion: disabled / 1) | ARMv6 to A7: instruction set, divide, FPU. **Needs measuring** | 1 |
| **pcsx_rearmed** (PS1) | `r23l aced3eb`, VFPv4 + NEON v2, Debian 8.3.0-2 | `classic_armv7_a7` (`pin:pcsx_rearmed Makefile.libretro:400-425`): `HAVE_NEON = 1`, `HAVE_NEON_ASM = 1`, `ARCH = arm`, `BUILTIN_GPU = neon`, `DYNAREC = ari64`; `-ffast-math` always (`Makefile:5`); the Makefile refuses Thumb for the dynarec ("must disable thumb as ari64 can't handle it", `head:pcsx_rearmed Makefile.libretro:145`) | the shipped file has the ari64 dynarec and the NEON GTE and NEON GPU (`ELF`: `ari64_*`, `gte_neon.o`, `gpu_neon`, `psx_gpu_if`). Pinned Makefile has no async GPU/SPU or threaded dynarec; HEAD has `USE_ASYNC_CDROM/GPU/SPU ?= 1` and `NDRC_THREAD ?= 1` (`head:... Makefile.libretro:7-11`). Onion: `pcsx_rearmed_drc = enabled`, `pcsx_rearmed_spu_interpolation = "off"` | nothing for the A7 flags (already built for it); the benefit would come from a **newer commit** that can use the second core: not tested, not a rebuild. The cores note already says PS1 is the default that is too slow for some games | 3 (version bump, separate ticket) |
| **mame2003_plus** (arcade) | `4bdef31`, v7 VFPv3-D16, no NEON, Debian 8.3.0-2, stripped | `classic_armv7_a7` (`pin:mame2003_plus Makefile:254-280`), `ARM = 1`; effective `-O2` (`:826`) | the ARM assembly CPU cores `USE_CYCLONE := 1`/`USE_DRZ80 := 1` are set only in a different branch (`:471-472`, the `miyoo`-class platform), **not** in the A7 branch; the CPU comment says `CPU_ARCH` is unused (`:8`). Onion: `mame2003-plus_cpu_clock_scale = default`, `frameskip = disabled`, `sample_rate = 48000`, `dcs_speedhack = enabled` (`repo:.../MAME 2003-Plus/*.opt`) | compiler options only; the interpreters of the arcade CPUs are C | 1 |
| **fbalpha2012_cps1, cps2, cps3, neogeo** (CPS-1/2/3, Neo Geo) and `fbalpha2012` (RApp) | cps1/cps2: v7 VFPv3-D16 (Ubuntu/Linaro 5.4.0); cps3/neogeo: v7 NEON v1 (Arm 8.2.1); `fbalpha2012`: `e0c7990` | `classic_armv7_a7` (`head:...makefile.libretro:180-242`); effective `-O2` (`:399-522`) | `HAVE_NEON`, `BUILTIN_GPU = neon`, `USE_DYNAREC = 1` inert (summary 5); C Musashi 68000 | for cps1/cps2 the same compiler gap as above; for cps3/neogeo the gap is VFPv4 and `-O` only. Onion: `fba-fm-interpolation`/`fba-sample-interpolation = "4-point 3rd order"`, `fba-cyclone = disabled` (`repo:.../FB Alpha/FB Alpha.opt`) | 1 (cps1, cps2), 3 (cps3, neogeo) |

Other systems' cores, one line each (full rows in the CSV):

- **snes9x** (Satellaview, Sufami Turbo): `bc3bbb2`, v7 VFPv3-D16, a7 branch `pin:snes9x Makefile:166`, `-O3` last (`:627`); option `snes9x_audio_interpolation = "gaussian"` in Onion's `.opt`. Wave 1 with the others.
- **mgba** (SGB, and the GBA migration fallback, cores note 1.1): `0.10-dev ec5ecb26d`, v7 VFPv3-D16; a7 branch `pin:mgba Makefile.libretro:122-150`; `-DDISABLE_THREADING` (`:435`); effective `-O3` (`:432`). HEAD has no Makefile (CMake), so a rebuild must be at the pinned commit. Wave 1.
- **FBNeo** (the default known to be too slow, cores note 1.1): ARMv6 Raspbian build; `head:fbneo Makefile:362-381` sets `USE_CYCLONE = 1`, `HAVE_NEON = 1`, `USE_EXPERIMENTAL_FLAGS = 1` for the a7 branch and takes `-O3` (`:617`); the shipped file already contains Cyclone (`bCycloneEnabled`, `fbneo-cyclone`), whose option text says "Use at your own risk, it could improve performance on some emulated systems for low-end devices, but there are known side effects : savestates won't be compatible with normal interpreter, and some systems won't work" (`ELF:fbneo_libretro.so`), and Onion ships it disabled (`fbneo-cyclone = "disabled"`, `repo:.../FinalBurn Neo/FinalBurn Neo.opt`). So FBNeo's biggest lever is a user setting with a savestate cost, not a recompile. Wave 3.
- **Beetle PCE (accurate)** (needs 1900 MHz, cores note): `69d3566`, v7 VFPv3-D16; a7 branch present; C only. Wave 3.
- **SwanStation** (`km_duckswanstation_xtreme_amped`): ARMv8-A attributes, links `libGL`; no source repository could be confirmed (a fork by an unknown author). Not read.
- The other ~85: a7 branch present in 77 of the 99 whose Makefile was read (`head:`/`pin:` per CSV column `a7_branch`); 22 have none (`cannonball, cap32, crocods, dosbox_pure(+0.9.7), ecwolf, fake08, frodo, genesis_plus_gx, gme, lutro, mednafen_pcfx, meteor, nekop2, neocd, nxengine, reminiscence, retro8, sameduck, uzem, vemulator, x1`); for those the platform would be `unix` with explicit flags, not read.

### 1.4 The shipped-binary classes (read from the binaries, recounted)

50 v7 VFPv3-D16 no NEON; 18 ARMv6; 16 v7 NEON v1; 12 A7 (`7VE`, VFPv4, NEON v2, divide); 9 v7 VFPv4 no NEON; 4 v7 VFPv4 NEON v1; 1 ARMv8-A. Identical to the CPU note. Column `class_` in the CSV.

---

## 2. What the tree already does with the device's second core

| Part | State | Source |
|---|---|---|
| Supafaust PPU thread | on, pinned to cores 0 and 1 by Onion's options | `repo:static/configs/Saves/CurrentProfile/config/Supafaust/Supafaust.opt` |
| mGBA, gambatte, picodrive, gpSP, FCEUmm, PCE FAST, mame2003_plus, FBA 2012 | single-threaded: mGBA builds with `-DDISABLE_THREADING` (`pin:mgba Makefile.libretro:435`); no thread primitive in the others' Makefiles or option lists (`ELF`, `pthread_create` checked in gambatte, gpsp, fceumm, fbneo, mgba, snes9x, mame2003_plus, mednafen_pce, fbalpha2012_neogeo/cps2: absent; present in supafaust; pcsx_rearmed links `libpthread.so.0`) | sweep; `ELF` |
| PCSX ReARMed | the shipped `r23l` has no async-GPU/threaded-dynarec option strings (`ELF:pcsx_rearmed_libretro.so`: only `pcsx_rearmed_async_cd`, `_drc`, `_frameskip*`) | `ELF` |
| RetroArch | `video_threaded = "false"`; `threaded_data_runloop_enable = "true"` (a task thread, not the frame); audio is written from the main thread (`oss` driver, blocking) | `repo:...retroarch.cfg:3011,3091`; `RA-patch:src/audio/drivers/oss_miyoomini.c` |

## 3. Compiler-level options and their real constraints

Toolchain facts come from the CPU note (GCC 8.3 in the image, Arm A-profile 8.3-2019.03, glibc 2.28 sysroot) and are not re-read: I could not open the image.

### 3.1 CPU options

`-mcpu=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -marm` or the branch's `-marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -march=armv7ve` (CPU note 1.2, 2.4). Use `-march=armv7ve+simd -mfpu=neon-vfpv4` if the branch's `-march` has to be repeated for C++ (RetroArch uses that spelling, `RA-patch:src/Makefile.miyoomini:125`). No new fact to add.

### 3.2 `-O2`, `-O3`, `-Ofast`

- GCC 8.3: `-O3` adds `-finline-functions -funswitch-loops -fpredictive-commoning -fgcse-after-reload -ftree-loop-vectorize -ftree-loop-distribution -ftree-loop-distribute-patterns -floop-interchange -floop-unroll-and-jam -fsplit-paths -ftree-slp-vectorize -fvect-cost-model -ftree-partial-pre -fpeel-loops -fipa-cp-clone` to `-O2` (`GCC8.3:-O3`). `-Ofast` "enables all -O3 optimizations. It also enables optimizations that are not valid for all standard-compliant programs. It turns on -ffast-math" (`GCC8.3:-Ofast`).
- `-ffast-math` sets `-fno-math-errno -funsafe-math-optimizations -ffinite-math-only -fno-rounding-math -fno-signaling-nans -fcx-limited-range -fexcess-precision=fast` (`GCC8.3:-ffast-math`); `-funsafe-math-optimizations` "can result in incorrect output for programs that depend on an exact implementation of IEEE or ISO rules" (`GCC8.3:-funsafe-math-optimizations`).
- **What this means for emulators:** cores that forbid or limit it are in 1.2 point 7 (`virtualjaguar`, `mame2003_plus` for FMA, `fbneo`, `ecwolf`, `chailove`). `pcsx_rearmed` runs with `-ffast-math` always on (`pin:... Makefile:5`), so it is the one default whose shipped behaviour already accepts it.
- **The ARM manual ties vectorising floating point to unsafe maths:** "If the selected floating-point hardware includes the NEON extension (e.g. -mfpu=neon), note that floating-point operations are not generated by GCC's auto-vectorization pass unless -funsafe-math-optimizations is also specified. This is because NEON hardware does not fully implement the IEEE 754 standard for floating-point arithmetic (in particular denormal values are treated as zero)" (`GCC8.3:ARM Options, -mfpu`). This settles the "needs checking" in the CPU note 3.1: only integer loops are auto-vectorised without the unsafe flags, and only at `-O3` or with `-ftree-vectorize`.
- `-fno-math-errno` (in the branch) is a separate, mild flag; `-Ofast -fno-fast-math` (the `virtualjaguar` form, last wins) keeps the `-O3` family without the maths half.
- Recommendation for the build ticket: `-O3` with `-fno-math-errno -ffp-contract=off`, no `-ffast-math`, as the starting point for every core; allow `-ffast-math` per core only after the screenshot comparison in 5.4 shows no change. This is a judgement; the primary sources above give the options, not the gain.

### 3.3 `-flto`, `-fwhole-program`

LTO makes "all the function bodies ... instantiated as if they had been part of the same translation unit" (`GCC8.3:-flto`). The branch's `-flto=4 -fwhole-program -fuse-linker-plugin` mixes the two; see 1.2 point 3. In this development environment the image is emulated and the compiler "crashes at random", RetroArch's own LTO build is too long to finish (`repo:docs/agents/dev-environment.md:9-10,30`, as the CPU note 4.2 reads it): LTO builds of cores must be run through CI, with `-j` low.

### 3.4 `-fprofile-generate` / `-fprofile-use` (PGO)

- GCC 8.3: "You must use -fprofile-generate both when compiling and when linking your program"; `-fprofile-use` then enables `-fbranch-probabilities -fvpt -funroll-loops -fpeel-loops -ftracer -ftree-vectorize -ftree-loop-distribute-patterns`; by default a mismatch with the source "can be turned into a warning by using -Wcoverage-mismatch. ... this may result in poorly optimized code" (`GCC8.3:-fprofile-generate`, `-fprofile-use`); `-fprofile-update=prefer-atomic` is chosen automatically with `-pthread` (matters for supafaust's threads).
- It needs (a) the instrumented object run on the target (device or `qemu-arm` in the image: the image has qemu, CPU note 2.1) so that `.gcda` files are written; (b) the same compiler version and source for the use pass; (c) a training run representative of the content.
- **Cross-profiling with GCC 8 works in principle** (the profile is data produced by the target run and read by the host compiler), but I found no primary statement that says so for ARM; **not established**. A libretro core is a shared object loaded by a frontend, so the training run needs either the real RetroArch on the device or a small headless loader built in the image. The `.gcda` files are written when the core's destructor runs at exit; Onion's `keymon` ends RetroArch through `terminate_retroarch()` (cores note 2.1, `keymon.c`), so a clean exit path has to be checked: **needs trying**.
- PGO is a second pass, only after plain `-O3`+LTO has been accepted.

### 3.5 Newer GCC against glibc 2.28 and libstdc++ 6.0.25

- The device libstdc++ is `6.0.25` (inventory), which is GCC 8.1's (`libstdc++ ABI`). The manual says binaries linked against a newer libstdc++ do not run on an older one ("The reverse (backwards compatibility) is not true"). Any C++ core built with a newer GCC must therefore carry its own libstdc++: `-static-libstdc++ -static-libgcc`, which the upstream branch already passes for GCC 5 or newer (`pin:gambatte Makefile.libretro:140-141`, in every branch read) and which `GCC8.3:-static-libstdc++` describes ("freeze the version of libstdc++ used by the program"). Whether the image's `libstdc++.a` is built position-independent so it can go into a `.so` is **not established**; the check is `readelf -r` on the result or a link attempt.
- glibc: the 110 shipped files need at most `GLIBC_2.28` (1.2 point 8). A newer toolchain must be built (or configured) against a 2.28 sysroot so that no `GLIBC_2.29+` symbol enters (crosstool-NG still has glibc-2.28 symbols, `crosstool-ng/crosstool-ng` `config/libc/glibc.in:65`, but I did not try a build). The Arm toolchain Onion uses already has a 2.28 sysroot that matches the device (CPU note 1.2).
- **What a newer GCC buys is not established.** I found no primary source comparing GCC 8 and a newer GCC on Cortex-A7 emulator code. The `-mtune=cortex-a7` cost tables and the vectoriser improved between releases, but that is general knowledge, not a cited fact. Do not make it a precondition; test it only as a variable after the 8.3 rebuild is accepted (one core, same flags).

### 3.6 Other flags

| Flag | Source | Verdict for this device |
|---|---|---|
| `-fomit-frame-pointer` | "Enabled by default at -O" (`GCC8.3`); every branch also passes it | nothing to do |
| `-funroll-loops` | the branch says `-fno-unroll-loops`; `-fprofile-use` turns unrolling on selectively | **needs measuring** against the A7's instruction cache; cache sizes of this SoC are not given by any primary source I could read (Arm's Technical Reference Manual is rendered by JavaScript, CPU note 1.1). Measure on the device: `ls /sys/devices/system/cpu/cpu0/cache/` or read CLIDR/CCSIDR from a test program |
| `-ftree-vectorize` | on at `-O3` (`GCC8.3`) | on only if the effective level is `-O3` (1.2 point 1) |
| `-fno-plt` | "Do not use the PLT for external function calls in position-independent code ... with -fno-plt all external symbols are resolved at load time" (`GCC8.3:-fno-plt`) | small, load-time cost; **needs measuring** only for cores that call libc heavily in the frame loop (memcpy, math) |
| `-ffunction-sections -fdata-sections -Wl,--gc-sections` | smaller files; "These options affect code generation. They prevent optimizations ... using relative locations inside a translation unit" (`GCC8.3:-ffunction-sections`) | already in the branch; the manual warns of a speed cost, nothing measured |
| `-marm` vs `-mthumb` | the branch uses `-marm`; the `pcsx_rearmed` dynarec refuses Thumb (`head:... Makefile.libretro:145`) | keep `-marm`. Thumb-2 for smaller code: no primary source; **needs measuring**, not a first experiment |
| `-flto` linker plugin | `GCC8.3:-fuse-linker-plugin` ("gold or GNU ld 2.21 or newer") | present in the image if the Arm toolchain's `ld` is recent; not checked |

---

## 4. RetroArch itself

### 4.1 Built

`-Ofast -flto -ffast-math -fomit-frame-pointer`, A7 flags, `HAVE_NEON = 1`, `-DHAVE_ARM_NEON_ASM_OPTIMIZATIONS`, `-Wl,--gc-sections -s` (`RA-patch:src/Makefile.miyoomini:21,104,125-140,150-153,160-168`, CPU note 2.1). Nothing left at the compiler level.

### 4.2 Build-time features that cost something on this device

All of these are compiled in (`RA-patch:src/Makefile.miyoomini:35-95`): `HAVE_THREADS`, `HAVE_NETWORKING`, `HAVE_COMMAND` (the UDP command interface), `HAVE_CHEEVOS` and `HAVE_NETPLAYDISCOVERY` (Mini Plus only, `:112-115`), `HAVE_RUNAHEAD`, `HAVE_REWIND`, `HAVE_OVERLAY`, `HAVE_GFX_WIDGETS`, `HAVE_DSP_FILTER`, `HAVE_VIDEO_FILTER`, `HAVE_GDI`, `HAVE_7ZIP`, `HAVE_CHD`. Which of them cost CPU or RAM while a game runs is **not established**: no source quantifies them, and the runtime settings turn the heavy ones off (4.3). Candidates to test by A/B (CPU time per fixed frame count, 5.4): `network_cmd_enable = "true"` (`retroarch.cfg:3110`, opens a UDP socket; the stock port is 55355, `libretro/RetroArch command.h`), `log_verbosity = "true"` with `retroarch -v` in every launch script (`repo:static/packages/Emu/*/Emu/*/launch.sh`, 52 scripts, and `runtime.sh:138`), `input_overlay_enable = "true"`. Removing a feature from the build is a patch to a file Onion does not own; do it only if an A/B shows a difference.

### 4.3 Runtime settings that set per-frame cost (`repo:static/configs/RetroArch/.retroarch/retroarch.cfg`)

| Setting | Value | Effect | Line |
|---|---|---|---|
| `audio_driver` / `audio_resampler` / `audio_out_rate` | `oss` / **`nearest`** / `48000` | cheapest resampler already; with the audioserver RetroArch asks for the core's own rate (`new_rate = rate`, `RA-patch:src/audio/drivers/oss_miyoomini.c:70-90`), without it only 48/32/16/8 kHz | 16, 33, 30 |
| `audio_latency`, `audio_sync`, `audio_rate_control` | `64`, `true`, `true` | blocking audio write paces the frame; 64 ms is the buffer | 27, 35, 31 |
| `video_threaded`, `video_vsync`, `video_frame_delay`, `video_hard_sync` | `false`, `false`, `0`, `false` | nothing to gain | 3091, 3092, 3041, 3048 |
| `video_shader_enable`, `video_filter` | `false`, empty | no software filter | 3079, 3034 |
| `video_dingux_ipu_filter_type` | `0` | `DINGUX_IPU_FILTER_BICUBIC = 0` (`libretro/RetroArch os/dingux/dingux_utils.h`): the driver then uses its NEON integer scalers (`scale2x2_16 ... scale4x4_32`, `RA-patch:src/gfx/drivers/miyoomini/scaler_neon.c:1784-1831`) at a multiplier large enough to reach 80 % of the output size, and the vendor blitter finishes the scaling (`sdl_miyoomini_gfx.c:738-768, 949-952`). The plain-C nearest scaler (`scalenn_16/32`, `:225-`) is used only for `filter = nearest` | 3030 |
| `video_scale_integer` | `false` | | |
| `rewind_enable`, `run_ahead_enabled`, `preemptive_frames_enable` | all `false` | no cost | |
| `menu_driver` | `rgui` | the menu is not drawn in game | 2801 |
| `fps_show`, `statistics_show`, `memory_show` | `false` | nothing drawn | 125, 3006, 2795 |

**Is performance left unused in the video path?** The NEON scalers are present and are what the shipped default selects. Whether `nearest` (C scaler to the full output) or `bicubic` (NEON to an intermediate size, then hardware) is cheaper per frame for each core size: **needs measuring** (5.4, CPU time per fixed frame count with each `video_dingux_ipu_filter_type`).

### 4.4 Per-core option defaults Onion ships (`repo:static/configs/Saves/CurrentProfile/config/<core>/<core>.opt`)

Settings that trade accuracy for speed, and where Onion sits:

| Core | Option | Onion's value | Cheaper alternative the core offers |
|---|---|---|---|
| Gambatte | `gambatte_audio_resampler` | `sinc` (32-tap blipper) | Cosine (`cc`) |
| FCEUmm | `fceumm_overclocking` | `2x-Postrender` (extra emulated scanlines; costs frame time) | disabled |
| FCEUmm | `fceumm_sndquality` | `Low` | already lowest |
| FB Alpha 2012 / FBNeo | `*-fm-interpolation`, `*-sample-interpolation` | `4-point 3rd order` | lower-order or off |
| FBNeo | `fbneo-cyclone` | `disabled` | enable (savestate and compatibility cost, option text in 1.3) |
| Snes9x | `snes9x_audio_interpolation` | `gaussian` | `none` / `linear` |
| Supafaust | `supafaust_renderer` / `supafaust_h_filter` | `mt` / `phr256blend_auto512` | already on the threaded renderer |
| PicoDrive | `picodrive_renderer`, `picodrive_drc` | `good`, `enabled` | `fast` renderer |
| PCSX ReARMed | `pcsx_rearmed_spu_interpolation` | `off` | already off |
| Genesis Plus GX / mGBA / others | frameskip | disabled everywhere | frameskip trades smoothness for speed (core option text) |
| Beetle PCE FAST | `pce_nospritelimit` | `disabled` | already the cheap setting |

I did not check the option values each core accepts beyond the strings above. These are tuning levers, separate from the build.

---

## 5. Beyond the compiler

| Resource | What the tree does | Source |
|---|---|---|
| Second CPU core | only Supafaust uses it; see section 2 | |
| CPU governor in a RetroArch game | the Miyoo video driver sets **`performance`** when it starts (`sdl_miyoomini_set_cpugovernor(PERFORMANCE)`, `sdl_miyoomini_gfx.c:791`), pauses to `powersave` on SIGSTOP, and returns to `ondemand` on quit (`:634, :1018`); `runtime.sh` resets `ondemand` after the game (`runtime.sh:549`). The cores note's question "what is it during a game" is therefore answered: `performance`, which is the top entry of the cpufreq table (1200 MHz, inventory) unless a `cpuclock.txt` exists | `RA-patch:src/gfx/drivers/miyoomini/sdl_miyoomini_gfx.c` |
| Overclock | RetroArch reads `<config>/<core library name>/cpuclock.txt`, else `./cpuclock.txt`; a value in 100 to 2400 puts the governor to `userspace`, writes `scaling_setspeed` and programs the PLL through `/dev/mem` (`:454-575`). **Only two places in the tree create such a file**: `static/configs/Saves/CurrentProfile/config/lutro/cpuclock.txt` (1600) and Beetle PCE's launch script (1600 Mini, 1900 Mini Plus, `repo:static/packages/RApp/NEC - TurboGrafx-16 (Beetle PCE)/RApp/beetlepce/launch.sh:7,9`). **The default cores run at 1200 MHz**; a per-core `cpuclock.txt` is a data change, not a build change. Drastic calls a `cpuclock` command (`launch.sh:38`, `CUST_CPUCLOCK`); that command is not in the tree (`find static -name 'cpuclock*'` finds only the lutro data file), where it comes from is **not established** | `RA-patch`; `repo:` paths |
| Vendor 2D scaler | used: `MI_GFX` blit and flip each frame, `MI_GFX_WaitAllDone` before the next (`sdl_miyoomini_gfx.c:949-952`); the menu goes through `SDL_SoftStretch` and a flip | `RA-patch` |
| Audio | `oss` through `libpadsp` and the audioserver, cores note 2.1 | |
| CPU affinity of RetroArch's own threads | not set; only Supafaust sets affinity | `.opt` |

---

## 6. A build recipe and an order of work

### 6.1 The recipe (smallest reproducible form)

1. **A table, one row per core** (`cores.tsv`, committed): `core`, `repo`, `commit` (the hash from section 1.1 for the 49 where it exists; otherwise a commit chosen once and recorded), `makefile`, `subdir`, `make_args` (from `recipe:`, e.g. `snes9x2005_plus USE_BLARGG_APU=1`, `vice_xvic EMUTYPE=xvic`, `pcsx_rearmed DYNAREC=ari64 HAVE_NEON=1 BUILTIN_GPU=neon`, `recipe:` lines), `submodules` (yes for picodrive), `level` (the `-O` flags to append), `notes`. The columns `upstream_repo`, `recipe_makefile` and `recipe_args` of the CSV are the first fill.
2. **One script, `build-core.sh <core>`**, run inside the toolchain image the repository already has (`repo:Dockerfile`):
   - `git clone --filter=blob:none`, `git checkout <commit>`, `git submodule update --init` when the row says so;
   - `make -C <subdir> -f <makefile> platform=classic_armv7_a7 CC=... CXX=... AR=... <make_args>` with `CC`, `CXX`, `AR` set to the toolchain's `arm-linux-gnueabihf-*` (the branch does not set them, CPU note 4.2), `-j` low;
   - to fix the last-`-O`-wins problem without editing each Makefile: run `make` with `CC` and `CXX` pointing at a two-line wrapper that appends the chosen `-O` flags after all others (`exec arm-linux-gnueabihf-gcc "$@" -O3 -ffp-contract=off`). Because the wrapper puts them last they win; this is a design choice, not something I tried;
   - record the compile line of one C and one C++ file (`make -n`, or `V=1`) next to the artefact, and `arm-linux-gnueabihf-gcc -Q --help=optimizers` with the same flags for the `-ffast-math` question;
   - checks: `readelf -A` (expect `Tag_CPU_arch: v7`, `Tag_FP_arch: VFPv4`, `Tag_Advanced_SIMD_arch: NEONv1 with Fused-MAC`, `Tag_DIV_use`), `objdump -T` for any `GLIBC_2.29`+ or `GLIBCXX_3.4.26`+, `readelf -d` for NEEDED, size against the shipped file, `nm -D` for the libretro entry points only.
3. **Pinning**: the commit column; a rebuild at the shipped commit isolates compiler effects from code changes (the rule the CPU note 4.2 set). Where the Makefile at HEAD differs (mame2003_plus `-ffp-contract=off`, pcsx_rearmed threads, mgba CMake), building at the pin keeps the comparison honest and building at HEAD is a second, separate ticket.
4. **Output**: the `.so` under the original name into `static/build/RetroArch/.retroarch/cores/`; because the cores are committed binaries (CPU note 2.3), a ticket would commit the new file and the table row, and the build log in `docs/`.

### 6.2 Waves

| Wave | Cores | Why | Risk |
|---|---|---|---|
| 0 (one hour, no device) | run in the image: bare `gcc -Q --help=target`, `-Ofast -O2 -Q --help=optimizers` filtered for `fast-math`, the C++ compile line of one core, a `libstdc++.a` position-independence check | settles 3.2, 1.2 point 4, 3.5 | none |
| 1 | gambatte, mame2003_plus, mednafen_supafaust, mednafen_pce_fast, mednafen_supergrafx, fbalpha2012_cps1, fbalpha2012_cps2, mgba, snes9x | C or C++ interpreters and software renderers, shipped as no-NEON v7 or ARMv6 | low: same source, same commit |
| 1b | picodrive | code change, five systems; separate acceptance (video and sound of a few games, savestate load) | medium: submodule Cyclone, host compiler step |
| 2 | gpsp, fceumm | dynarec hot path (gpsp), already A7 (fceumm); C parts around them | low; expected small |
| 3 | fbalpha2012_cps3, fbalpha2012_neogeo, fbneo, mednafen_pce, genesis_plus_gx, nestopia, the remaining systems' cores in order of system popularity | already NEON v1 or slow-system cores | low to medium |
| separate tickets | pcsx_rearmed bump (threads), FBNeo Cyclone, option defaults of 4.4 | not compiler questions | savestate and accuracy changes |
| leave | `km_*` (4 cores), `mba_mini`, CMake cores (`arduous`, `easyrpg`, `hatari`, `tic80`, `scummvm`, `squirreljme`: not read) | no source or build system not read | |

### 6.3 The measurement that accepts or rejects a rebuild

Same content, fixed clock, one core at a time, shipped file against rebuilt file swapped by file name.

- **Clock:** `echo -n 1200 > "/mnt/SDCARD/Saves/CurrentProfile/config/<core library name>/cpuclock.txt"`. RetroArch then holds `userspace` at 1200 MHz (5, `sdl_miyoomini_gfx.c:560-574`); delete the file afterwards. Read `scaling_cur_freq` once at the end.
- **Unattended run:** `retroarch -L <core> --max-frames=3600 --max-frames-ss --max-frames-ss-path=<file>.png <content>` (the options exist at v1.22.2: `retroarch.c:6679, 6706-6709`). With `audio_sync = "true"` the run takes about 60 s of real time whatever the core does, so frame time cannot be read from the wall clock. **Read the process's CPU time instead:** `utime + stime` from `/proc/<pid>/stat` just before exit (or BusyBox `time`, in the applet list, inventory), for the same 3600 frames, and also with `audio_sync = "false"` as a throughput check if the loop proves unthrottled (**needs trying**: not established that it is). Lower CPU seconds per 3600 frames means more headroom at the same clock.
- **Why not RetroArch's own statistics:** `fps_show` and `statistics_show` are on-screen displays (`retroarch.cfg:125, 3006`); I found no option that writes frame times to a file, so I do not rely on them. The visual display is still useful for a person watching.
- **Content and state:** the same savestate-loaded scene per core (cores note 4.3); 5 runs per build alternating, the first discarded (file cache and swap, cores note 2.5); run `ps` and `vmstat` once per session to see swap activity.
- **Output equality:** the screenshot at frame 3600 of both builds, from the same state and input. Bit-identical is the expected result for integer code; any difference needs to be explained by FMA or fast-math (1.2 point 7) or the change is rejected for that core.
- **Decision rule, to be written down before measuring:** a minimum fraction of CPU time saved, set per system, plus no change in the screenshot for the integer cores. I give no threshold: no primary source gives one.

---

## 7. Cores not read, and open questions

### 7.1 Not read

- **No Makefile read** (build system not Makefile or path not found): `arduous`, `easyrpg`, `hatari` (CMake), `tic80` (CMake), `scummvm` (`backends/platform/libretro/build`), `squirreljme` (`makefilelibretro` in `ratufacoat`).
- **No upstream repository confirmed**: `km_duckswanstation_xtreme_amped`, `km_mame2003_xtreme`, `km_puae_xtreme_amped`, `km_superbroswar` (names suggest one author's forks; the GitHub organisations tried did not list them), `mba_mini` (info file `authors` not matched).
- **Read at HEAD only, feature switches not read** (only branch presence and the last `-O` flag): all non-default cores except `fbneo`, `mgba`, `mednafen_pce`, `snes9x`; the 22 cores without an a7 branch.
- **Branch read, features not**: snes9x, mgba, mednafen_supergrafx, nestopia, gearboy, gearsystem, genesis_plus_gx (no a7 branch at its pinned commit; its `rpi2`/`armv*` branches were not read), and every core outside 1.3.
- **Binary symbols read for**: gambatte, gpsp, fceumm, picodrive, pcsx_rearmed, fbneo, mgba, snes9x (have `.symtab`); `mame2003_plus`, `mednafen_supafaust`, `fbalpha2012_*`, `mednafen_pce` are stripped (strings only).
- **Cache sizes** of this SoC: not found in a primary source.
- Arm's Cortex-A7 Technical Reference Manual: not readable (JavaScript site).

### 7.2 Open questions (each with the measurement that settles it)

| # | Question | How |
|---|---|---|
| 1 | Does `-Ofast ... -O2` leave `-ffast-math` on in GCC 8.3? | in the image: `arm-linux-gnueabihf-gcc -Ofast -O2 -Q --help=optimizers` and look at the `fast-math`, `unsafe-math`, `finite-math` and `math-errno` lines |
| 2 | What does the image's `arm-linux-gnueabihf-gcc` default to (`-Q --help=target`)? Do `CROSS_COMPILE`/`UNION_PLATFORM` apply? | CPU note's open questions, same commands |
| 3 | Is the C++ compile line of a branch build missing `-march=armv7ve` (1.2 point 4)? | `make -n` for gambatte or supafaust |
| 4 | Do the ARM-assembly cores of picodrive build (Cyclone submodule, host compiler) and run correctly? | build at the pin with `git submodule update --init`; load a MD, an MS and a 32X game; savestate |
| 5 | How much does each wave-1 rebuild save? | 6.3, per core |
| 6 | Is the CPU time of NEON (bicubic) vs nearest scaling different per core size? | 6.3 with `video_dingux_ipu_filter_type` 0 and 2 |
| 7 | Do `network_cmd_enable`, `-v` logging and overlays cost anything in game? | 6.3 A/B |
| 8 | Is the `audio_sync = "false"` run actually unthrottled? | frames per wall-second over 3600 frames |
| 9 | Does a static `libstdc++` link into a core `.so` in the image? | link attempt, `readelf -r` |
| 10 | Does an instrumented core write `.gcda` when RetroArch is ended the way `keymon` ends it? | one instrumented gambatte under `qemu-arm` and on the device |
| 11 | Who built the 12 A7 files and the 18 ARMv6 files? | not recoverable from the binaries (CPU note) |
| 12 | Do the shipped `fbalpha2012_*` files come from HEAD? | no commit in the binaries; compare function lists after a build |
| 13 | What are the A7 cache sizes on this SoC? | `/sys/devices/system/cpu/cpu0/cache/` on the device, or CLIDR/CCSIDR |
| 14 | Does `-ffp-contract=off` or a different `-march` change savestate compatibility with the shipped cores? | load a savestate made by the shipped core into the rebuilt one, per core |
