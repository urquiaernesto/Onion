# FB Alpha 2012 CPS1, CPS2 and Neo Geo rebuild (#109): builds and pre-screen

The record of ticket #109: the three split FB Alpha 2012 Cores Onion ships, `fbalpha2012_cps1`, `fbalpha2012_cps2` and `fbalpha2012_neogeo`, rebuilt with #104's recipe (`third-party/cores/`, record in `docs/research/picodrive-rebuild/README.md`) in two Variants each, checked, compared with the shipped files and screened in the VM. Started 2026-12-02.

**State on 2026-12-02: builds, checks, the comparison with A and the plumbing screen done.** Real games, the device session and the winners are the batch's human ticket (`core-device-session`, #115), section 6. Each `.so` is its own decision: a failure in one does not hold up the others.

## 1. The Variants

| | Commit | Build | Isolates |
|---|---|---|---|
| A | unknown | the shipped file (`static/build/RetroArch/.retroarch/cores/fbalpha2012_<x>_libretro.so`) | baseline |
| B | HEAD, frozen | A7, libretro's flags (effective `-O2`) | CPU flags and GCC 8.3 |
| C | HEAD, frozen | B with `-Ofast` forced last | `-Ofast` |

HEAD of each repository (all three last committed 2026-07-28, dormant since):

| Core | Repository | Commit |
|---|---|---|
| `fbalpha2012_cps1` | `libretro/fbalpha2012_cps1` | `5542c1848ef81e92db311193b01dc349bc29d7cc` |
| `fbalpha2012_cps2` | `libretro/fbalpha2012_cps2` | `e3f3ae46f120228b74d41e2b2862f1fbf1d7eb5b` |
| `fbalpha2012_neogeo` | `libretro/fbalpha2012_neogeo` | `e092097037d494c50d17c5144a2758d68538061b` |

The rows are in `third-party/cores/cores.tsv`; `build-core.sh fbalpha2012_<x> <X>` builds one into `third-party/cores/build/out/fbalpha2012_<x>/<X>/`, with `compile-lines.txt`, `checks.txt` and `same-as.txt`. The `options` column (#108's, read by `core-options.sh`) is `-` for all six rows, as #108 settled: Onion's `FB Alpha/FB Alpha.opt` sets `fba-*` keys, which the split binaries never read (they read `fba2012cps1_*`, `fba2012cps2_*` and `fbalpha2012_neogeo_*`), so Onion runs them on their defaults today.

**Their defaults agree, and no pin is needed** (the batch's options sweep, 2026-12-02). No options file reaches any of the three Cores on the device, for A, B or C: RetroArch looks for `config/<library name>/<library name>.opt` (`FB Alpha 2012 CPS-1`, `FB Alpha 2012 CPS-2`, `FB Alpha 2012 Neo Geo`), Onion ships no such folder, `retroarch.cfg` sets `global_core_options = "false"`, and the `launch.sh` files pass only `-L`. A's option tables, read from the shipped files, give the same keys, value lists and defaults as HEAD's for all three: CPS1 (9 keys), CPS2 (9, with `controls` and without `diagnostics`, as at HEAD) and Neo Geo (8, plus the DIP switches built at run time from the driver in both). Only labels differ: CPS1 and CPS2 say `Hiscores` and `utilises` in A, `High scores` and `utilized` at HEAD, which shows A is older than HEAD for these two (section 4 could not tell).

The units each build must carry (`check-core.sh`): the 68000 interface `SekRun` (Musashi, C), the Z80 interface `ZetRun` and the driver's frame (`Cps1Frame`, `Cps2Frame`, `NeoFrame`), plus the QSound update `QscUpdate` for CPS1 and CPS2. CPS1 and Neo Geo compile their drivers as C++, so their units are written mangled (`_Z6SekRuni`); CPS2 compiles them as C. Each symbol survives LTO in B and C.

## 2. What the builds needed

Nothing beyond the recipe: no Makefile workaround, no `!-flag`, no submodule.

- **Effective `-O`:** the `classic_armv7_a7` block's `-Ofast` is followed on every compile line by the Makefile's trailing `CFLAGS += -O2 -DNDEBUG` (`makefile.libretro:438` in CPS1), so B is `-O2`, as the ticket's background says. C ends with the forced `-Ofast`.
- **`-fwhole-program` stays** on every compile line, as libretro writes it. The link's version script (`src/burner/libretro/link.T`) keeps the 25 `retro_*` entry points exported, the same 25 as A (section 4).
- **C and C++:** CPS1 68 lines (23 `gcc`, 45 `g++`), CPS2 56 (54 `gcc`, 2 `g++`), Neo Geo 81 (54 `gcc`, 27 `g++`), the link included. The link is `g++` with `-static-libgcc -static-libstdc++` (the Makefile's GCC ≥ 5 branch): the rebuilt Cores need no `libstdc++.so`, where all three shipped files do.
- **Generated sources:** `m68kmake` (the Musashi generator) is built with the host's `gcc` (`CC_SYSTEM = gcc` in the Makefile), not through the wrapper, and is not in `compile-lines.txt`.
- **Inert switches**, as the optimising note found: `HAVE_NEON`, `BUILTIN_GPU = neon` and `USE_DYNAREC` are assigned in the block and read nowhere; the 68000 is the C Musashi core (`a68k` is MIPS only). No Variant has a code path that A lacks.

The order on a C++ compile line of CPS1's B, paths and defines shortened:

```
arm-linux-gnueabihf-g++-8 -c -osrc/burn/drv/capcom/d_cps1.o ... -Ofast -flto=4 -fwhole-program -fuse-linker-plugin ... -falign-functions=1 -falign-jumps=1 -falign-loops=1 ... -fno-unroll-loops ... -march=armv7ve -O2 -DNDEBUG ... -marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard
```

C's lines are the same with ` -Ofast` appended.

## 3. Checks on every build

`check-core.sh` with the units, every line `ok` for B and C. A checked the same way (no units: it is stripped):

| Core | Variant | CPU (v7 + divide + Virtualization, VFPv4, NEON) | newest GLIBC | GLIBCXX | `libstdc++.so` | units | size | Build ID | same as |
|---|---|---|---|---|---|---|---|---|---|
| CPS1 | A | **no**: v7, VFPv3-D16, no NEON (Ubuntu/Linaro GCC 5.4) | 2.7 | 3.4.21 | **needed** | - | 1.46 MB | `a2413972` | |
| CPS1 | B | ok | 2.4 | none | no | all four | 2.38 MB | `0695c0b4` | none |
| CPS1 | C | ok | 2.15 | none | no | all four | 2.49 MB | `b24f91a9` | none |
| CPS2 | A | **no**: v7, VFPv3-D16, no NEON (Ubuntu/Linaro GCC 5.4) | 2.7 | 3.4.21 | **needed** | - | 1.24 MB | `3eb5b556` | |
| CPS2 | B | ok | 2.4 | none | no | all four | 2.18 MB | `ab46afed` | none |
| CPS2 | C | ok | 2.4 | none | no | all four | 2.27 MB | `6903ec27` | none |
| Neo Geo | A | **no**: v7 with divide and Virtualization, but VFPv3 and NEONv1 without FMA (Arm GCC 8.2.1) | 2.4 | none | **needed** | - | 1.63 MB | none | |
| Neo Geo | B | ok | 2.4 | none | no | all three | 2.14 MB | `43431fd4` | none |
| Neo Geo | C | ok | 2.15 | none | no | all three | 2.23 MB | `21cf75ca` | none |

No Variant has `TEXTREL`. The rebuilt Cores need `libc`, `libm` and `ld-linux-armhf.so.3`; the shipped ones also need `libstdc++.so.6` and `libgcc_s.so.1`, which the device has. B and C differ in every Core (`same-as.txt` empty).

**Reproducible:** all six built a second time, from the same clones after `git clean`, came out byte-identical to the first build.

**Built again after #117 on 2026-12-02**, from new clones: the same sizes and Build IDs, every `checks.txt` ends with `end - every check ran`, and every `same-as.txt` is empty.

## 4. Compatibility with A

No commit is claimed for A: the binaries carry none. What was compared instead, Variant by Variant, against the shipped file:

**Exported symbols and names** (`third-party/cores/compare-core.sh <core> <names file>`, which writes `compare.txt` next to each Core): the global dynamic symbols, and which of a list of names each Core carries as a string. The list for each Core is every driver short name in HEAD's `src/burn/drv/` (the ROM set names the Core can recognise) and every Core option key in HEAD's `libretro.cpp`:

```
d=build/src/fbalpha2012_cps1-5542c184
{ grep -rh -A1 --include='*.c' --include='*.cpp' '^struct BurnDriver ' $d/src/burn/drv |
    sed -n 's/^[[:space:]]*"\([^"]*\)",.*/\1/p'
  grep -oh '"fba2012cps[12]_[a-z0-9_]*"' $d/src/burner/libretro/*.cpp | tr -d '"'
} | sort -u > build/compare/fbalpha2012_cps1.names
```

(Neo Geo writes its keys as `CORE_OPTION_NAME "_aspect"`; those were expanded to `fbalpha2012_neogeo_aspect` and so on.)

| Core | exports, B and C | names, B and C |
|---|---|---|
| CPS1 | same: 25 as A | same: 236 of 236 as A |
| CPS2 | same: 25 as A | same: 292 of 293 as A |
| Neo Geo | same: 25 as A | same: 318 of 330 as A |

`ffight`, `avsp` and `mslug3` are among them, with every clone of each. The names in neither Core are `sfa`, stored only as the tail of `xmvsfa` (GCC merges a string that ends another, in A as in B), and twelve drivers in the Neo Geo repository that its Makefile does not compile (`bagman`, `ckong`, `mario`, `neocdz` and others; `hero` again only as the tail of `ridhero`). **The comparison is one-sided:** the list comes from HEAD's sources, so a set only A supports, one HEAD's sources no longer name, is invisible to it. Deriving the list from A itself was not feasible: A is stripped, and its driver names are only strings among about 53 000 (CPS1, `strings -n 2`), reachable as such only through relocations of the driver tables (`BurnDriver`'s first field), which no tool of the recipe reads. The probe of section 4 (a set no driver names is refused the same way) does not close the gap either.

**The closing audit of #109 closed that gap** (2026-12-02): it read the driver tables themselves in all nine binaries and found that A, B and C of each Core carry identical short names in identical order: 227 for CPS1, 284 for CPS2, 316 for Neo Geo. So no set is known only to A. The audit's reading was not run again for this note, and no tool of the recipe makes it; `compare-core.sh` still checks only the names it is given.

**ROM-set behaviour**, under miniretro for one frame, A, B and C on the same files, comparing the Core's `[FBA]` log lines and miniretro's exit:

| Content | A | B and C |
|---|---|---|
| synthetic `ffight.zip`, `avsp.zip`, `mslug3.zip` with `neogeo.zip` (section 5) | loads | the same lines |
| the same set missing its first ROM | refused: `ROM index 0 was not found`, with the same CRC | the same lines |
| `mslug3.zip` without `neogeo.zip` | refused: `Failed to find archive: .../neogeo` | the same, without A's extra `Cannot find driver.` |
| a set no driver names (`nosuchset.zip`), CPS2 and Neo Geo | refused (`Cannot find driver.` / `Cannot load this game.`) | the same lines |
| `nosuchset.zip`, CPS1 | **crashes** (SIGSEGV) | **crashes** the same way |

So every Variant recognises the same set names, wants the same ROMs by CRC and size, and refuses the same way. Two differences say A is not HEAD:

- **Neo Geo:** A logs `[FBA] Cannot find driver.` where B and C do not. That line left `libretro.cpp` in `1bdb32b` ("Cleanups", 2023-02-26), so the shipped Neo Geo was built from before it. A's version string is `v0.2.97.29`; B's and C's are `v0.2.97.29 e092097`, with the commit the Makefile now appends.
- **CPS1 and CPS2:** nothing found that tells A from HEAD; version `v0.2.97.28` in all three. Not a pin.

The CPS1 crash on an unknown set is in the shipped Core too and is no regression. In RetroArch it needs a `.zip` that no CPS1 driver names opened with this Core.

## 5. Pre-screen in the VM (plumbing)

No freely redistributable test ROM exists for these drivers, so `third-party/cores/romset.py` writes a **synthetic set**: a zip with every ROM the driver names (with STDROMPICKEXT, the board's too: the Neo Geo BIOS), each file zeros with its last four bytes chosen so that it has the CRC and size the driver asks for. FB Alpha 2012 finds ROMs by the CRC in the zip's directory and their size (`libretro.cpp`, `open_archive`), so the Core loads the set and runs what zeros make of the hardware: the 68000 and Z80 run, the video and sound paths run, no game. The same input for every Variant, and no copyrighted data. `.github/scripts/tests/cores.test.sh` checks that a set has every ROM of a driver with its size and CRC.

```
python3 -I romset.py build/content/cps1 ffight <cps1>/src/burn/drv/capcom/d_cps1.cpp
python3 -I romset.py build/content/cps2 avsp <cps2>/src/burn/drv/capcom/d_cps2.c
python3 -I romset.py build/content/neogeo mslug3 <neogeo>/src/burn/drv/neogeo/d_neogeo.cpp
python3 -I romset.py build/content/neogeo neogeo <neogeo>/src/burn/drv/neogeo/d_neogeo.cpp
screen-core.sh fbalpha2012_cps1 build/content/cps1/ffight.zip    # and avsp, mslug3
```

CPS1's set lacks only its five optional PLDs (`A_BOARD_PLDS`, which the Core logs as not found and skips).

**Two fixes to the pre-screen's miniretro were needed first** (`third-party/cores/Dockerfile`), both crashes of A as much as of B and C:

1. **miniretro resets the Core right after loading the game**, before the first `retro_run`; RetroArch does not. FB Alpha 2012's `retro_reset` runs a frame, and its draw buffer (`pBurnDraw`) is set only in `retro_run`: every FBA 2012 Core segfaulted in `DoDraw` (seen with `gdb-multiarch` on B). The reset is taken out of the build.
2. **miniretro gives ffmpeg the Core's sample rate as it is**, and ffmpeg's `-ar` takes only an integer: CPS1 reports 31842.1 Hz, ffmpeg exited and miniretro died on the pipe (exit 141). The rate is rounded.

Both change miniretro for every Core. When this note was first written, PicoDrive's and FCEUmm's screens had been run with the reset. Since then (b780204c) every Core's pre-screen has been run again with both fixes, PicoDrive's and FCEUmm's included, so every pre-screen figure in the notes of this batch is without the reset, except the PicoDrive tables of #108 (`docs/research/core-bench-kit/README.md`) and #117 (`docs/research/core-tooling-fixes/README.md`), which say so.

`screen-core.sh` with each Core's defaults (options column `-`): 600 frames from boot, then 120 frames from the savestate A dumped at frame 300.

| Core | Variant | exit | A's savestate | peak memory | guest instructions | frames (every 60th) | audio | checks | verdict |
|---|---|---|---|---|---|---|---|---|---|
| CPS1 | A | 0 | ok (dumped it) | 25.67 MiB | 2 306 M | `2fc703e8` | `8284ba12` | - | baseline |
| CPS1 | B | 0 | ok | 25.63 MiB | 2 320 M | `2fc703e8` | `8284ba12` | ok | pass |
| CPS1 | C | 0 | ok | 25.73 MiB | 2 267 M | `2fc703e8` | `8284ba12` | ok | pass |
| CPS2 | A | 0 | ok (dumped it) | 45.10 MiB | 6 275 M | `2fc703e8` | `8284ba12` | - | baseline |
| CPS2 | B | 0 | ok | 44.79 MiB | 5 858 M | `2fc703e8` | `8284ba12` | ok | pass |
| CPS2 | C | 0 | ok | 44.85 MiB | 5 630 M | `2fc703e8` | `8284ba12` | ok | pass |
| Neo Geo | A | 0 | ok (dumped it) | 114.48 MiB | 8 246 M | `554a53f1` | `3e562299` | - | baseline |
| Neo Geo | B | 0 | ok | 113.91 MiB | 8 364 M | `554a53f1` | `3e562299` | ok | pass |
| Neo Geo | C | 0 | ok | 114.16 MiB | 6 419 M | `554a53f1` | `3e562299` | ok | pass |

The peaks are GNU time's `%M`, in KiB, shown in MiB (`screen.csv`: CPS1 A 26 288, B 26 244, C 26 344; CPS2 A 46 180, B 45 868, C 45 924; Neo Geo A 117 224, B 116 644, C 116 900). This note gave them as MB before, the KiB divided by 1000; the earlier runs' figures below are converted the same way.

Run again after merging #108's tooling: the same verdicts, hashes and instruction counts (to within a few hundred guest instructions), peaks within 0.5 MiB. `tests/screen-faults.sh` passes on the patched miniretro.

Run again after #117 on 2026-12-02: the same verdicts, hashes and instruction counts as before, and the peak is qemu's own, no longer miniretro's ffmpeg child. CPS1 and CPS2 read about 52 MiB before; Neo Geo read 111.2–111.9 MiB, already qemu's own, and its 2.4–2.7 MiB rise is run-to-run noise (B and C stay below A).

Run again on 2026-12-02 with the pre-screen as the batch's closing audits left it (finding V1, `docs/research/core-tooling-fixes/README.md`, section 11), the figures above (`build/screen/fbalpha2012_<x>/`): the screens kept until then predated `record_exit`, and `screen-core.sh --verdict` gave their nine rows none. The same six passes, hashes and instruction counts (to a few hundred), every `record_exit` 0, and peaks within 0.25 MiB of the run before.

No veto against A in any Core. Every Variant runs to the end. A dumped the savestate at frame 300, and B and C loaded it: A's `ok` in the table says only that it dumped one, since `screen-core.sh` never has A load its own. B and C stay within A's memory (mostly qemu's own; Neo Geo's 64 MiB of sprite ROM shows): C's 0.05 MiB over A for CPS1 is the only excess, against a margin of max(8 MiB, 10 %).

**What this does not say.** The zeros draw nothing and play nothing: each of the ten frames `screen-core.sh` keeps, one in every 60, is one colour and the audio is silence, so the frame and audio hashes agree by construction (CPS1 and CPS2 even share them) and test only that each Variant hands miniretro a frame and samples of the right shape. The guest instruction count is the one hint: C runs fewer than A in every Core (2 %, 10 %, 22 %), B runs 1 % more than A for CPS1 and Neo Geo and 7 % fewer for CPS2. That is code running over zeros, not a game, and says nothing yet about speed on the device.

## 6. What the human ticket must run

The device session (`core-device-session`, #115), with the batch's tooling (#108, `docs/research/core-bench-kit/README.md`), measures A against B and C of each Core on real content, with the Core's defaults (no `.opt` reaches these Cores today, section 1). One kit per `.so`, each with the one timed scene #115 names, and no other:

| Core | Game | Scene | Why | Needs |
|---|---|---|---|---|
| CPS1 | Final Fight (`ffight`) | stage 1, the boss fight | the 68000, many sprites, YM2151 and OKI sound | the parent set `ffight.zip`; a savestate made with A |
| CPS2 | Alien vs. Predator (`avsp`) | stage 1, with at least four enemies on screen | many sprites, QSound, the CPS2 decryption | the parent set `avsp.zip`; a savestate made with A |
| Neo Geo | Metal Slug 3 (`mslug3`) | stage 1 | a late, large Neo Geo game: big sprites, CMC42 and SMA protection | `mslug3.zip` with a matching `neogeo.zip` beside it; a savestate made with A |

As #115 asks of every scene: the savestate is made a few seconds before it, and the 1800 frames must stay inside it, the boss fight especially, with the same input for every Variant where the scene needs one. And of these three Cores: each set must match its Core, CPS1 and CPS2 at 0.2.97.28 and Neo Geo at 0.2.97.29 (section 4), verified against the Core's own set data. A Core refuses a set that lacks a ROM it wants by CRC and size, naming the ROM's index (`ROM index 0 was not found` for the first, section 4).

A savestate made with A that a Variant refuses goes to the release notes, not a veto (#104, #109).

## 7. Acceptance

Not decided here: in #115, per `.so`. The winner is the fastest Variant with at most 0.90 of A's device CPU time (equal-weight geometric mean over the timed scenes), clean video and audio, and peak memory within max(8 MiB, 10 % of A); otherwise A stays.
