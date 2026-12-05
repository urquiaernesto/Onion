# Snes9x rebuild (#112): builds and pre-screen

The record of ticket #112: Snes9x (`snes9x_libretro.so`, Snes9x 1.61) rebuilt with #104's recipe (`third-party/cores/`, record in `docs/research/picodrive-rebuild/README.md`) in three Variants, checked, and screened in the VM. Started 2026-12-02.

**State on 2026-12-02: builds, checks and the plumbing screen done.** Real games, the device session and the winner are the batch's human ticket (`core-device-session`, #115), section 5.

Onion runs this Core for Satellaview, Sufami Turbo and the Snes9x RApp. The SNES default (Beetle Supafaust) and SFC netplay (Snes9x 2005) are other Cores, not in this ticket.

## 1. The Variants

| | Commit | Build | Isolates |
|---|---|---|---|
| A | `bc3bbb2` (2022-12-26) | the shipped file (`static/build/RetroArch/.retroarch/cores/snes9x_libretro.so`), Debian GCC 8.3, ARMv7 with VFPv3-D16 and no NEON | baseline |
| B | `bc3bbb28c1723742d102c867e264574915d7c8ef` | A7, libretro's flags (effective `-O3`) | CPU flags and GCC 8.3 |
| C | `bc3bbb28` | B with `-Ofast` forced last | `-Ofast` |
| D | `204ea1c0b851f960cbf223075eb1c25641cb483c` (master, 2026-11-17, Snes9x 1.63) | as C | the Version bump |

The rows are in `third-party/cores/cores.tsv`; `build-core.sh snes9x <X>` builds one into `third-party/cores/build/out/snes9x/<X>/`, with `compile-lines.txt`, `checks.txt` and `same-as.txt`. Every row's `options` column names `static/configs/Saves/CurrentProfile/config/Snes9x/Snes9x.opt`, the Core options Onion ships. Make runs in `libretro/` with `libretro/Makefile`; no submodule is needed.

The units each build must carry (`check-core.sh`), each still defined after LTO in B and C and in A:

| Unit | B and C (C++ names) | D |
|---|---|---|
| the 65816's per-line events | `_Z21S9xDoHEventProcessingv` | the same |
| the APU (SPC700 and DSP) | `_Z13S9xAPUExecutev` | the same |
| the PPU | `_Z15S9xUpdateScreenv` | `S9xUpdateScreen` |
| SuperFX | `_Z14S9xSuperFXExecv` | `S9xSuperFXExec` |
| SA-1 | `_Z10S9xSA1Initv` | the same |
| Satellaview (BS-X) | `_Z9S9xGetBSXj` | `S9xGetBSX` |

HEAD moved the PPU, SuperFX and BS-X code to C (`extern "C"` or `.c` files), so D names those unmangled. `S9xMainLoop` is inlined away at `bc3bbb2`. Sufami Turbo has no unit of its own: it loads through `CMemory::LoadMultiCartInt`, which LTO clones as `.constprop.<n>` in B and C, a name that is not stable between builds.

## 2. What the builds needed

Nothing beyond the recipe as #104 left it: no Makefile workaround, no `!-flag`. Points to know:

- **The C++ lines get the A7's `-march` only from the recipe.** In `libretro/Makefile`, the `classic_armv7_a7` block puts `-marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard` in `CXXFLAGS` and appends `-march=armv7ve` to `CFLAGS` only, and later `CFLAGS := $(CXXFLAGS)` throws that away: no upstream compile line at `bc3bbb2` has a `-march` at all. The wrapper appends `-marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard` last to every line. Counted in each `compile-lines.txt`: every line (B and C: 54 `g++` and 1 `gcc` compile lines and the `g++` link; D: 24 `g++` and 34 `gcc` compile lines and the `g++` link) ends with those flags (then ` -Ofast` in C and D). At HEAD the 34 C lines also carry upstream's `-march=armv7ve`; its C++ lines still do not.
- **The last `-O`:** B `-O3`, from the Makefile's `CXXFLAGS += -O3 -DNDEBUG` after the block's `-Ofast` (`libretro/Makefile:628` at `bc3bbb2`, `:634` at HEAD). C and D end with the forced `-Ofast`.
- **LTO only at `bc3bbb2`.** The block there carries `-flto=4 -fwhole-program -fuse-linker-plugin`, and LTO happens at the link through GCC's linker plugin, as in PicoDrive and FCEUmm (about 2 000 `.lto_priv` symbols in B and C). HEAD dropped LTO from the block (`fae2fea`, "turn LTO/LTCG off by default"; `LTO=-flto` turns it back on) and added `-fno-strict-aliasing` everywhere (`890b5d4`: the code breaks the aliasing rules "in too many places to enumerate"). So D isolates the Version bump together with upstream's own switch to no LTO and no type-based aliasing; D has no `.lto_priv` symbol. If D wins or loses narrowly, a D with `LTO=-flto` is the obvious next Variant.
- **`-static-libgcc -static-libstdc++`** are on every link line (the block's GCC ≥ 5 branch); none of the rebuilt Cores needs `libstdc++.so`.
- **HEAD is a different Core in places**, by its log (81 commits after `bc3bbb2`): the SuperFX executor is snes9x2010's (`4bf888bc` runs it at snes9x2010's speed), the audio resampler was replaced with frame-aligned delivery (`e66433e2`), the DSP is skipped on frames the frontend drops (`81d14478`), MSU-1 is snes9x2010's C code, file I/O goes through the libretro VFS, and the savestate format moved from version 11 to 14.

Two lines from B's `compile-lines.txt`, flags shortened, show the order:

```
arm-linux-gnueabihf-g++-8 -I../libretro ... -Ofast -flto=4 -fwhole-program -fuse-linker-plugin ... -falign-functions=1 -falign-jumps=1 -falign-loops=1 ... -fno-unroll-loops -fmerge-all-constants -fno-math-errno -marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -O3 -DNDEBUG ... -fno-rtti -pedantic -fno-exceptions -c -o../apu/apu.o ../apu/apu.cpp -marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard
arm-linux-gnueabihf-g++-8 -fPIC -shared -Wl,--version-script=link.T -Wl,--no-undefined -osnes9x_libretro.so <objects> -static-libgcc -static-libstdc++ -lm -marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard
```

### Options at HEAD

Onion's `Snes9x.opt` sets 41 keys. At `bc3bbb2`, `snes9x_gfx_hires` is already a dead key (no such option). At HEAD three more things change:

- `snes9x_gfx_clip` is gone.
- `snes9x_sndchan_1` … `_8` (`enabled`) became `snes9x_sndchan_volume_1` … `_8`, default `100`: the same, all channels at full volume.
- New keys: `snes9x_superfx_timing` (default `compat`, snes9x2010's per-line budget), `snes9x_mode7_hires`, `snes9x_mode7_hires_bilinear`, `snes9x_msu1_enhanced_audio`. The screen ran them at their defaults.

Shipping D would leave ten dead keys in the `.opt`; harmless, but worth a line when it ships.

From the batch's options sweep; no pin is needed, and none can close the first point:

- **The SuperFX budget is a code change, not an option.** A gives the GSU about 370 cycles per NTSC line (`fxemu.cpp:32` at `bc3bbb2`, × 5/2 at 21 MHz), scaled by `snes9x_overclock_superfx`. D gives about 397 at `100%` (`fxemu.c:4651`, `libretro.cpp:462` at `204ea1c0`), × 2 at 21 MHz, with `snes9x_superfx_timing` at its default `compat`. So D's GSU gets about 7 % more budget per line than A's at the normal clock and about 20 % less at 21 MHz. The overclock option moves in 10 % steps (90 % gives about 357), so no value matches A's 370; it falls on the Super FX scene, as part of the Version bump.
- `snes9x_msu1_enhanced_audio` (default enabled) changes the sample rate only for MSU-1 content; no scene of #115 is MSU-1.
- `snes9x_mode7_hires` and `_bilinear` default to disabled, A's behaviour. `snes9x_gfx_clip = "enabled"` (A: windows always on) and `snes9x_sndchan_1` … `_8 = "enabled"` (all channels at full volume) give the same result in D, which has no such keys. Every other key keeps its name, values and default. B and C are at A's commit.

## 3. Checks on every build

`check-core.sh` with the six units (A checked the same way, from the shipped file):

| Variant | CPU (v7 + divide + Virtualization, VFPv4, NEON) | newest GLIBC | GLIBCXX | `libstdc++.so` | units | size | same as |
|---|---|---|---|---|---|---|---|
| A | FAIL: VFPv3-D16, no NEON, no divide | 2.4 | 3.4.21 | FAIL: needs it | all six | 1.56 MB | |
| B | ok | 2.4 | none | no | all six | 2.96 MB | none |
| C | ok | 2.15 | none | no | all six | 2.95 MB | none |
| D | ok | 2.17 | none | no | all six | 3.80 MB | none |

A's two failures describe the shipped file, not a build of this ticket: it is a generic ARMv7 build that links the device's `libstdc++.so.6`, `libgcc_s.so.1` and `libz.so.1`. The rebuilt Cores need `libc`, `libm` and `ld-linux-armhf.so.3` only, and carry their own zlib (`unzip/`).

Build IDs: B `fac7c80a`, C `29dc5509`, D `f83623dd`.

**Reproducible:** B, C and D built a second time, from the same clones after `git clean` and in the image with the zlib below, came out byte-identical to the first build.

**Built again after #117 on 2026-12-02:** the same Build IDs, every `checks.txt` ends with `end - every check ran`, and every `same-as.txt` is empty.

## 4. Pre-screen in the VM (plumbing)

The repository already carries a freely redistributable SNES program: Artemio Urbina's 240p Test Suite (GPL), `static/packages/App/Display Calibration (240pSuite)/App/240pSuite/240pSuite.sfc`, copied to `third-party/cores/build/content/` because colima mounts only the home directory. In 600 frames from boot it reaches and holds its main menu (LoROM, 4 Mbit, no coprocessor): it runs the 65816, the PPU and the APU, and none of SuperFX, SA-1, BS-X or Sufami Turbo.

**The screen needed the device's zlib.** The shipped Core needs `libz.so.1`, which qemu-arm's root (the Debian 10 glibc of the build image) lacked: miniretro could not load A, the baseline failed, and no Variant was judged. `third-party/cores/Dockerfile` now installs Debian 10's `zlib1g:armhf` in the build stage and copies `libz.so.1` next to the glibc that the screen stage copies. The faults test (`tests/screen-faults.sh`) passes in the new image.

`screen-core.sh snes9x build/content/240pSuite.sfc`: 600 frames from boot with Onion's options, then 120 frames from the savestate A dumped at frame 300. Run again after #117 on 2026-12-02: the peak is qemu's own, no longer miniretro's ffmpeg child (about 53.1–53.2 MiB for every Variant in the first run). Run again on 2026-12-02 with the pre-screen as the batch's closing audits left it (finding V1, `docs/research/core-tooling-fixes/README.md`, section 11), the figures below (`build/screen/snes9x/240pSuite.sfc/`): every `record_exit` 0, and the verdicts, hashes and instruction counts of the run before.

| Variant | exit | A's savestate | peak memory | guest instructions | frames (every 60th) | audio | checks | verdict |
|---|---|---|---|---|---|---|---|---|
| A | 0 | ok (dumped it) | 33.71 MiB | 3 814 M | `de8a5986` | `80f4671d` | - | baseline |
| B | 0 | ok | 30.51 MiB | 3 831 M | `de8a5986` | `80f4671d` | ok | pass |
| C | 0 | ok | 30.56 MiB | 3 831 M | `de8a5986` | `80f4671d` | ok | pass |
| D | 0 | refused | 37.34 MiB | 3 004 M | `de8a5986` | `80f4671d` | ok | pass; release note: refused A's savestate |

No veto against A. A dumped the savestate at frame 300; B and C loaded it and D refused it: A's `ok` in the table says only that it dumped one, since `screen-core.sh` never has A load its own. Every Variant draws the same ten sampled frames (every 60th, frames 0 to 540) and the same audio. D is the only Variant that peaks above A, by 3.62 MiB (10.8 %; the run before read 3.27 MiB, 9.6 %), inside the max(8 MiB, 10 %) margin, which is 8 MiB at this size; B and C peak 3.20 and 3.15 MiB below A. The peaks are GNU time's `%M`, in KiB (A 34 520, B 31 244, C 31 296, D 38 232). D refuses A's savestate: HEAD's format is version 14, `bc3bbb2`'s 11 (`snapshot.h`), so shipping D needs a line in the release notes for Satellaview and Sufami Turbo savestates. D runs about 21 % fewer guest instructions on this menu; B and C are within 0.5 % of A. These are hints about the tooling and a menu, not about games: memory is mostly qemu's own.

## 5. What the human ticket must run

The device session (`core-device-session`, #115), with the batch's tooling (#108), measures A against B, C and D on real content, with Onion's options. The scenes are the four #115 names, and no other: two timed, and two smoke scenes, which run once per Variant, must reach gameplay and leave a screenshot, and are not ranked:

| | Game | Scene | Why | Needs |
|---|---|---|---|---|
| ⏱ timed | Star Fox | the first stage | Super FX: HEAD's executor is snes9x2010's, a different code path from B and C, with another cycle budget (section 2) | the ROM; a savestate made with A, and one made with D |
| ⏱ timed | Donkey Kong Country | 1-1 | no coprocessor: the 65816, the PPU and the APU, as the RApp runs most games | the ROM; a savestate made with A, and one made with D |
| 🔥 smoke | a Satellaview game | to gameplay | why Onion ships this Core | the BS-X BIOS `BS-X.bin` in the system folder; the game |
| 🔥 smoke | a Sufami Turbo game | to gameplay | why Onion ships this Core | the base cartridge `STBIOS.bin` in the system folder; the game |

As #115 asks of every timed scene: the savestate is made a few seconds before it, and the 1800 frames must stay inside it.

Neither BIOS is redistributable, so Satellaview and Sufami Turbo were not run here: only BS-X's unit (`S9xGetBSX`) is checked. D cannot load A's savestates: each of its timed scenes starts from a savestate made with D at the same point (`D:state=<file>`). A savestate or netplay refused across builds goes to the release notes, not a veto (#112).

## 6. Acceptance

Not decided here: in #115. The winner is the fastest Variant with at most 0.90 of A's device CPU time (equal-weight geometric mean over the timed scenes), clean video and audio, and peak memory within max(8 MiB, 10 % of A); otherwise A stays.
