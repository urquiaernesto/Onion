# PicoDrive rebuild (#104): builds, pre-screen, device session

The record of ticket #104: the Fork's first recipe for libretro Cores (`third-party/cores/`), PicoDrive built in six variants, screened in the VM and measured on the Miyoo Mini Plus. Started 2026-12-01.

**State on 2026-12-02: builds and tooling done, and #104 closes with them. The pre-screen with real games, the device session and the winner moved to #107,** ready for the driver: they need content only the driver has (section 4) and the device.

## 1. The variants

| | Commit | Build | Isolates |
|---|---|---|---|
| A | `688c90d5` | the shipped file (`static/build/RetroArch/.retroarch/cores/picodrive_libretro.so`) | baseline |
| E | `688c90d5` | A7, libretro's flags, `NO_ARM_ASM=1` | CPU flags alone |
| B | `688c90d5` | A7, libretro's flags (effective `-O3`) | ARM assembly |
| C | `688c90d5` | B with `-Ofast` forced last | `-Ofast` |
| D | `1890c293` (master, 2026-09-26) | as C | the Version bump |
| F | `1890c293` | D with `-falign-functions=16 -falign-loops=16` forced last | code alignment |

The rows are in `third-party/cores/cores.tsv`; `build-core.sh picodrive <X>` builds one into `third-party/cores/build/out/picodrive/<X>/`, with `compile-lines.txt` (every compile and link line as run) and `checks.txt`.

## 2. What the builds needed

Three things in libretro's `platform=classic_armv7_a7` block do not build as written with GCC 8.3, and the recipe works around each without editing a Makefile:

1. **`-fwhole-program` at `688c90d5`.** With it, `tools/mkoffsets.sh` compiles its probe (`const int32_t val = ...`) to an object with no `.rodata`, writes an empty `pico_int_offs.h`, and every `*_arm.S` fails on undefined `OFS_*` symbols. On a shared library it would also hide the `retro_*` entry points. HEAD dropped the flag. Rows E, B and C remove it (`!-fwhole-program`).
2. **The CPU flags live in `CFLAGS` only.** The LTO link line gets `LDFLAGS`, so `lto1` generated code for the cross GCC's default target (ARMv7, VFPv3-D16) and rejected dr_flac's NEON intrinsics. `build-core.sh` forces `-marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard` on every line; on a compile line they repeat the Makefile's own.
3. **At HEAD, Cyclone's generator is built by a sub-make that exports `CC=gcc`.** A `CC=` on make's command line reaches every sub-make and wins over that export, so the generator was built for ARM and could not run. The recipe passes the tools through the environment instead.

The last `-O` wins, as the ticket says: on a C line of B the Makefile gives `-Ofast ... -O3`, and C, D and F end with the forced `-Ofast`. At `688c90d5` the link line has neither `-flto` nor `-O`: GCC's linker plugin still runs LTO on the slim objects, with the optimisation level they were compiled with. PicoDrive has no C++ for the target: the only `g++` is Cyclone's generator, built for the host.

F was first defined, in #104, as D without `-falign-*=1 -fno-unroll-loops`; it came out byte-identical to D (section 3), and the driver chose on 2026-12-02 to make it test alignment instead.

### Options at HEAD (D and F)

Found by the options sweep of the batch's closing audits (2026-12-02). **D and F are pinned to `picodrive_fmchip=ym3438`** (`third-party/cores/pins.tsv`, which the pre-screen and the kit apply):

- **The FM chip.** `688c90d5` (A, E, B, C) reads `picodrive_dacnoise` (`platform/libretro/libretro.c:1960`), which sets `POPT_EN_FM_DAC` only on `"enabled"`, a value its list does not offer, and `retro_init` (`:2254`) starts without it: A never sets `ST_DAC`. `1890c293` (D, F) reads `picodrive_fmchip` instead (`libretro.c:2010-2016`; `"ym2612"` sets `POPT_FM_YM2612`), whose declared default, `"off"`, is not one of its values, so RetroArch keeps the first, `ym2612` (`core_option_manager.c:991`, `:1021-1025`). Onion's `.opt` sets only `picodrive_dacnoise = "off"`, which D and F ignore. With `ym2612` the YM2612 runs its DAC-distortion path in every FM channel (`ym2612.c:1314`, `ym2612_arm.S:861-863`) and the status reads decay (`pico/memory.c:1509`, `:1527`): a different, slightly costlier chip than A's, with different audio. `ym3438` leaves the flag clear, which is A's behaviour. miniretro answers no value for a key it was not given, so in the VM D and F already ran as A (the screens' identical audio of B, C, D and F shows it); the drift was on the device only.
- **Dead or harmless keys.** `picodrive_overscan` is read by neither commit; `picodrive_dacnoise` is read by A but has no effect (`"off"` is its default). New keys at `1890c293` default to A's behaviour: `picodrive_smstms` (`SMS`; SG-1000 graphics modes only), `picodrive_fm_filter` (`off`, the direct path at the sound rate as A). `picodrive_sound_rate = "44100"` is still a value; the input, SMS type and mapper keys gain values and keep their defaults. A's binary carries `1.99-688c90d5` and the same 19 keys as that commit's source.

**Shipping D or F means adding `picodrive_fmchip = "ym3438"` to `PicoDrive.opt`**, or choosing `ym2612` on purpose, with its own measurement.

## 3. Checks on every build

`check-core.sh` (run by `build-core.sh`; its verdicts are tested in `.github/scripts/tests/cores.test.sh`):

| Variant | CPU (v7 + divide + Virtualization, VFPv4, NEON) | newest GLIBC | GLIBCXX | `libstdc++.so` | units | size |
|---|---|---|---|---|---|---|
| A | **no**: ARMv6, VFPv3, NEONv1 (it uses NEON, never `sdiv`) | 2.7 | none | no | no Cyclone, DrZ80, SVP dynarec | 1.4 MB |
| E | ok | 2.7 | none | no | `sh2_drc_init` | 1.4 MB |
| B | ok | 2.7 | none | no | `CycloneRun DrZ80Run sh2_drc_init ssp1601_dyn_run` | 2.0 MB |
| C | ok | 2.15 | none | no | same as B | 2.1 MB |
| D | ok | 2.16 | none | no | same as B | 2.5 MB |
| F | ok | 2.16 | none | no | same as B | 2.6 MB |

"7VE": GCC records `-march=armv7ve` as `Tag_CPU_name: "7VE"` in an object, but the link merges glibc's crt files, built for `armv7-a`, and every Core says `"7-A"`, as the twelve shipped Cores the earlier notes class as A7 do. `check-core.sh` reads 7VE from its two extensions instead: `Tag_DIV_use: Allowed in v7-A with integer division extension` and `Tag_Virtualization_use`.

Two more facts from `readelf`, not vetoes:

- **B, C, D and F carry `TEXTREL`**: the ARM assembly is not position-independent. glibc on ARM loads such a library, but every page it relocates is copied on write. A and E have none.
- **F as first defined was byte-identical to D** (same build ID). Its lines lost the four flags, but they changed nothing: the Makefile's later `-falign-functions=2` already overrides `=1`, and with `-mtune=cortex-a7` GCC 8 does not pad jumps or loops nor unroll loops by default. F now forces the optimising note's `-falign-functions=16 -falign-loops=16`: it is 20 KB larger than D, with another build ID, and runs about 0.1 % more guest instructions in the plumbing screen.

**Built again after #117 on 2026-12-02:** every `checks.txt` ends with `end - every check ran` and every `same-as.txt` is empty. Build IDs: E `e1912d44`, B `17646750`, C `8567e37c`, D `9429b8db`, F `87af7bfc`.

`build-core.sh` now writes `same-as.txt` next to each Core: the other variants that built a byte-identical file, on both sides, forgotten when a rebuild differs. It is a note for whoever reads the results, never a failed build: two such rows measure the same thing, and one of them can stay off the device.

### Reproducible

A clean checkout built all five rows again, from new clones, and every Core came out byte-identical to the first build.

### Same attributes as the toolchain image

Row B built with `-fno-lto` forced, once in the arm64 Debian 10 image (`arm-linux-gnueabihf-gcc-8 (Debian 8.3.0-2) 8.3.0`) and once in Upstream's toolchain image (`GNU Toolchain for the A-profile Architecture 8.3-2019.03`): `readelf -A` of the two Cores is identical, and identical to the LTO build of B. LTO itself could not be compared: in the emulated amd64 image `lto1` crashed with a segmentation fault on all six attempts (the emulation, `docs/agents/dev-environment.md`).

The toolchain image also differs in one way that matters to a build there: its GCC answers `-dumpversion` with `8.3.0`, which the Makefile's `bc` test cannot parse, so neither `-march=armv7ve` nor `-static-libgcc -static-libstdc++` would be added. Debian's answers `8`.

## 4. Pre-screen in the VM (stage 1)

Run with real faults injected (a Core that crashes, one that hangs, one that refuses the savestate, one that takes 80 MiB, a failed `checks.txt`), every verdict comes out with the right reason. A crash or a hang is named before the savestate it then could not load, a hang is stopped by `SCREEN_TIMEOUT`, a failed A judges no variant, and qemu-user in colima's arm64 VM dies cleanly on SIGSEGV. The audio hash is of the decoded samples (miniretro writes Ogg Vorbis, whose container has a random serial).

`screen-core.sh picodrive <content> [--state <A's savestate>] [--system <BIOS dir>]` runs A and every built variant under `qemu-arm` (Debian 12's 7.2, with QEMU's `libinsn` plugin) in `davidgfnet/miniretro` at `bf278c52`, with Onion's PicoDrive options, and writes `third-party/cores/build/screen/picodrive/<content>/screen.csv` with the vetoes applied (hang, crash, failed checks, peak memory over A's by more than max(8 MiB, 10 %): 8192 KiB of GNU time's `%M`). A RetroArch savestate (rzip, `RASTATE`) is unpacked to the Core's own data first.

**A refused savestate of A is not a veto** (the driver, 2026-12-02, as #104's acceptance says): the variant passes with `release note: refused A's savestate`. With `--state`, miniretro stops when the load fails, so such a variant is marked `not screened` instead: it needs a savestate of its own at the same scene, made with it.

**The faults are a test now:** `third-party/cores/tests/screen-faults.sh` builds fake Cores from `tests/fake-core.c` and runs the real `screen-core.sh` on them (about a minute and a half, colima only, not in `ci`). Its first run found that a hung Core leaves its Ogg file cut short and the screen stopped on ffmpeg's error; such a run's audio hash is now `unreadable`.

**Plumbing only so far.** Run again on 2026-12-02 with the pre-screen as the batch's closing audits left it (finding V1, `docs/research/core-tooling-fixes/README.md`, section 11), on the Cores built again after #117: a synthetic 32 KB Mega Drive ROM (`build/content/loop.md`, a 68000 loop at 0x200 that counts in `d0` and stores it to RAM, no game), 300 frames from boot, then 120 frames from a RetroArch-format savestate made with A (A's own dump at frame 150, wrapped as `RASTATE`: `build/screen/picodrive/states/A-state.state`), then the same again with B given a savestate of its own (`--state B:B-own.bin --option B:picodrive_input1=6`):

| Screen | Variant | exit | state | peak memory | guest instructions | frames (every 60th) | audio | checks | verdict |
|---|---|---|---|---|---|---|---|---|---|
| 300 frames from boot | A | 0 | ok (dumped it) | 21.50 MiB | 294 M | `f95c09b2` | `ff793c62` | - | baseline |
| | E | 0 | ok | 21.62 MiB | 294 M | same | same | ok | pass |
| | B | 0 | ok | 21.45 MiB | 212 M | same | `dc7fb27f` | ok | pass |
| | C | 0 | ok | 21.44 MiB | 213 M | same | `dc7fb27f` | ok | pass |
| | D | 0 | ok | 21.72 MiB | 210 M | same | `dc7fb27f` | ok | pass |
| | F | 0 | ok | 21.63 MiB | 210 M | same | `dc7fb27f` | ok | pass |
| 120 frames from A's savestate | A | 0 | ok (loaded it) | 21.50 MiB | 128 M | `6e206477` | `19f0212a` | - | baseline |
| | E | 0 | ok | 21.65 MiB | 128 M | same | same | ok | pass |
| | B | 0 | ok | 21.52 MiB | 91.7 M | same | `401cf4e3` | ok | pass |
| | C | 0 | ok | 21.50 MiB | 92.0 M | same | `401cf4e3` | ok | pass |
| | D | 0 | ok | 21.64 MiB | 87.9 M | same | `401cf4e3` | ok | pass |
| | F | 0 | ok | 21.63 MiB | 88.0 M | same | `401cf4e3` | ok | pass |
| the same, B given its own savestate | B | 0 | own | 21.52 MiB | 91.8 M | `6e206477` | `401cf4e3` | ok | pass; from its own savestate |

The peaks are GNU time's `%M`, in KiB, shown in MiB, from the three retained `screen.csv` (`build/screen/picodrive/`: `loop.md`, `loop.md@A-state.state` and `loop.md@A-state.state-own`; from boot A 22 012, E 22 140, B 21 960, C 21 956, D 22 240, F 22 148; from A's savestate A 22 020, E 22 172, B 22 040, C 22 020, D 22 156, F 22 152; B from its own 22 036). In the third, the other variants load A's savestate again, with the same verdicts.

D and F run with their pin, `picodrive_fmchip=ym3438` (section 2), which the pre-screen applies from `pins.tsv`. Every `record_exit` is 0, and no verdict changed from the earlier runs; the frame and audio hashes are theirs, the peaks moved by at most 0.3 MiB and the counts by a few hundred instructions. No veto against A: every variant exits 0 and loads A's savestate. From boot, A dumped it at frame 150, the same bytes as before, and the others loaded it: A's `ok` there says only that it dumped one. In the second screen every variant, A included, loads the RetroArch-format file made from that dump. The frames compared are the ones `screen-core.sh` keeps, one in every 60, not every frame: five of the 300 from boot and two of the 120 from the savestate, and every variant draws the same ones. The peaks are qemu's own; the 54 MB the first screen read (KiB divided by 1000: about 53 MiB) counted miniretro's ffmpeg child. Hints: the variants with ARM assembly execute about 28 % fewer guest instructions than A and E from boot and 28–31 % fewer from the savestate, and their audio hash differs from A's and E's (the assembly YM2612 and mixer); F runs about 0.1 % more than D. This says the tooling works, nothing about the games.

*This section said the counts for A and B from boot (294 M, 212 M) were about 13 % below #117's table (337 M, 263 M), likely because of miniretro's reset after loading: wrong.* #117's table, like #108's, ran another program, a `bra.s *` loop. Rebuilt and screened without the reset, it counts 334 M and 260 M (`docs/research/core-tooling-fixes/README.md`, section 3): the reset accounted for about 1 %, the program for the rest.

**Still to run**, with the driver's content:

| Game | Scene | Needs |
|---|---|---|
| Virtua Racing (MD) | crossing the finish line | the ROM; a savestate made with A a few seconds before the line |
| Mortal Kombat II (32X) | first stage | the ROM; a savestate made with A in the stage |
| Sonic CD (Mega-CD) | special stage | the disc image; the Mega-CD BIOS; a savestate made with A in the stage |

## 5. Device session (stage 2)

`bench-kit.sh picodrive <matrix> <content dir> [variants]` lays out `cores-bench/` for the root of the SD card; `device-bench.sh` inside it runs the whole matrix unattended under `nohup` and writes `results.csv`, a screenshot of each run's last frame and `soc.txt` (the SoC check of `miyoo-mini-plus-soc-acceleration.md`, 1.1). `bench-report.sh results.csv` gives the median CPU time per variant and game against A's, leaving out the warm-up round. **Since #108** the kit is one folder per `.so` (`cores-bench/picodrive/`), and the report ranks Variants on CPU time less a one-frame control: `docs/research/core-bench-kit/README.md`.

Conditions it sets: Onion's `LD_LIBRARY_PATH` and `LD_PRELOAD` (`runtime.sh`), 1200 MHz through its own `cpuclock.txt` (RetroArch-patch reads `./cpuclock.txt` when the Core's config folder has none; the script notes one if it exists), `audio_sync` and `video_vsync` off, `--max-frames`, 5 rounds in rotated order, whether RetroArch's log says the savestate loaded, the screen handed to RetroArch as Onion hands it to a game (`runtime.sh` stopped with SIGSTOP, MainUI ended with SIGTERM and then SIGKILL, `runtime.sh` resumed at the end, which starts MainUI again), savestates, saves, history and runtime logs kept out of the driver's folders. *Until the retrospective of `cores-1` (2026-12-02) it stopped MainUI itself with SIGSTOP and resumed it; MainUI no longer receives SIGSTOP.*

More of what `device-bench.sh` does, from the audit against RetroArch 1.22.2 and RetroArch-patch: the savestate counts as loaded only when the log has `Loading state "..."` and no `Failed to load state` (the "entry state ... succeeded" line only means the load was queued; `cores.test.sh` checks this on lines copied from RetroArch's source, each with its file and line); a run past `RUN_LIMIT` seconds (600) is stopped and recorded with exit 124; the clock is the one RetroArch-patch logs (`[CPU]: Set clock`); the Core options are a copy of Onion's inside the kit, since D and F add options to the file they read; messages stay in English.

Checked against the RetroArch and RetroArch-patch sources, and against a fake `retroarch` in BusyBox; not run on the device yet. Two risks the first device run must look at:

- **MainUI was stopped, not ended, and that launch hung.** The worry here was RetroArch's video driver freeing MainUI's MMA buffers. What happened on the device was different: beside a MainUI stopped with SIGSTOP, RetroArch's SDL waits forever in `ioctl(VT_WAITACTIVE)` for the VT MainUI holds (`docs/research/device-access/savestate-recipe.md`, section 0). `device-bench.sh` no longer sends MainUI SIGSTOP: it stops `runtime.sh`, ends MainUI and resumes `runtime.sh`, which starts MainUI again; `device-smoke.sh` proves that launch on the device.
- **CPU time includes RetroArch's start and exit**, the same for every variant, so the percentage against A understates the Core's own difference. A one-frame run per game would measure that part and could be subtracted.

## 6. Acceptance

Not decided: needs sections 4 and 5, in #107. The winner is the fastest variant with at least 10 % less CPU time than A, no visible or audible regression and peak memory within margin; only it is committed, under its original name. If it cannot load the old savestates it still ships, with a line in the release notes.
