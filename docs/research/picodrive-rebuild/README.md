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

`build-core.sh` now writes `same-as.txt` next to each Core: the other variants that built a byte-identical file, on both sides, forgotten when a rebuild differs. It is a note for whoever reads the results, never a failed build: two such rows measure the same thing, and one of them can stay off the device.

### Reproducible

A clean checkout built all five rows again, from new clones, and every Core came out byte-identical to the first build.

### Same attributes as the toolchain image

Row B built with `-fno-lto` forced, once in the arm64 Debian 10 image (`arm-linux-gnueabihf-gcc-8 (Debian 8.3.0-2) 8.3.0`) and once in Upstream's toolchain image (`GNU Toolchain for the A-profile Architecture 8.3-2019.03`): `readelf -A` of the two Cores is identical, and identical to the LTO build of B. LTO itself could not be compared: in the emulated amd64 image `lto1` crashed with a segmentation fault on all six attempts (the emulation, `docs/agents/dev-environment.md`).

The toolchain image also differs in one way that matters to a build there: its GCC answers `-dumpversion` with `8.3.0`, which the Makefile's `bc` test cannot parse, so neither `-march=armv7ve` nor `-static-libgcc -static-libstdc++` would be added. Debian's answers `8`.

## 4. Pre-screen in the VM (stage 1)

Run with real faults injected (a Core that crashes, one that hangs, one that refuses the savestate, one that takes 80 MB, a failed `checks.txt`), every verdict comes out with the right reason. A crash or a hang is named before the savestate it then could not load, a hang is stopped by `SCREEN_TIMEOUT`, a failed A judges no variant, and qemu-user in colima's arm64 VM dies cleanly on SIGSEGV. The audio hash is of the decoded samples (miniretro writes Ogg Vorbis, whose container has a random serial).

`screen-core.sh picodrive <content> [--state <A's savestate>] [--system <BIOS dir>]` runs A and every built variant under `qemu-arm` (Debian 12's 7.2, with QEMU's `libinsn` plugin) in `davidgfnet/miniretro` at `bf278c52`, with Onion's PicoDrive options, and writes `third-party/cores/build/screen/picodrive/<content>/screen.csv` with the vetoes applied (hang, crash, failed checks, peak memory over A's by more than max(8 MB, 10 %)). A RetroArch savestate (rzip, `RASTATE`) is unpacked to the Core's own data first.

**A refused savestate of A is not a veto** (the driver, 2026-12-02, as #104's acceptance says): the variant passes with `release note: refused A's savestate`. With `--state`, miniretro stops when the load fails, so such a variant is marked `not screened` instead: it needs a savestate of its own at the same scene, made with it.

**The faults are a test now:** `third-party/cores/tests/screen-faults.sh` builds fake Cores from `tests/fake-core.c` and runs the real `screen-core.sh` on them (about a minute and a half, colima only, not in `ci`). Its first run found that a hung Core leaves its Ogg file cut short and the screen stopped on ffmpeg's error; such a run's audio hash is now `unreadable`.

**Plumbing only so far.** With a synthetic 32 KB Mega Drive ROM (a 68000 loop, no game), 300 frames from boot and 120 frames from a RetroArch-format savestate made with A: every variant exits 0, loads A's savestate, peaks at 54 MB (qemu's own memory included) and draws the same frames. Hints: the variants with ARM assembly execute about 28 % fewer guest instructions than A and E (215 M against 298 M from boot), and their audio hash differs from A's and E's (the assembly YM2612 and mixer). This says the tooling works, nothing about the games.

**Still to run**, with the driver's content:

| Game | Scene | Needs |
|---|---|---|
| Virtua Racing (MD) | crossing the finish line | the ROM; a savestate made with A a few seconds before the line |
| Mortal Kombat II (32X) | first stage | the ROM; a savestate made with A in the stage |
| Sonic CD (Mega-CD) | special stage | the disc image; the Mega-CD BIOS; a savestate made with A in the stage |

## 5. Device session (stage 2)

`bench-kit.sh picodrive <matrix> <content dir> [variants]` lays out `cores-bench/` for the root of the SD card; `device-bench.sh` inside it runs the whole matrix unattended under `nohup` and writes `results.csv`, a screenshot of each run's last frame and `soc.txt` (the SoC check of `miyoo-mini-plus-soc-acceleration.md`, 1.1). `bench-report.sh results.csv` gives the median CPU time per variant and game against A's, leaving out the warm-up round.

Conditions it sets: Onion's `LD_LIBRARY_PATH` and `LD_PRELOAD` (`runtime.sh`), 1200 MHz through its own `cpuclock.txt` (RetroArch-patch reads `./cpuclock.txt` when the Core's config folder has none; the script notes one if it exists), `audio_sync` and `video_vsync` off, `--max-frames`, 5 rounds in rotated order, whether RetroArch's log says the savestate loaded, MainUI stopped with SIGSTOP and resumed at the end, savestates, saves, history and runtime logs kept out of the driver's folders.

More of what `device-bench.sh` does, from the audit against RetroArch 1.22.2 and RetroArch-patch: the savestate counts as loaded only when the log has `Loading state "..."` and no `Failed to load state` (the "entry state ... succeeded" line only means the load was queued; `cores.test.sh` checks this on lines copied from RetroArch's source, each with its file and line); a run past `RUN_LIMIT` seconds (600) is stopped and recorded with exit 124; the clock is the one RetroArch-patch logs (`[CPU]: Set clock`); the Core options are a copy of Onion's inside the kit, since D and F add options to the file they read; messages stay in English.

Checked against the RetroArch and RetroArch-patch sources, and against a fake `retroarch` in BusyBox; not run on the device yet. Two risks the first device run must look at:

- **MainUI is stopped, not ended.** RetroArch's video driver frees every MMA buffer when it starts, and Onion runs `freemma` after MainUI exits (`runtime.sh`), so MainUI may resume with its buffers gone. If it does, the fallback is to start the matrix as Onion starts an app, through `cmd_to_run.sh`, with MainUI ended.
- **CPU time includes RetroArch's start and exit**, the same for every variant, so the percentage against A understates the Core's own difference. A one-frame run per game would measure that part and could be subtracted.

## 6. Acceptance

Not decided: needs sections 4 and 5, in #107. The winner is the fastest variant with at least 10 % less CPU time than A, no visible or audible regression and peak memory within margin; only it is committed, under its original name. If it cannot load the old savestates it still ships, with a line in the release notes.
