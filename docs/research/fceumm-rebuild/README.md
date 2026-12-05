# FCEUmm rebuild (#110): builds and pre-screen

The record of ticket #110: FCEUmm (NES and Famicom Disk System) rebuilt with #104's recipe (`third-party/cores/`, record in `docs/research/picodrive-rebuild/README.md`) in three Variants, checked, and screened in the VM. Started 2026-12-02.

**State on 2026-12-02: builds, checks and the plumbing screen done.** Real games, the device session and the winner are the batch's human ticket (`core-device-session`, #115), section 5.

## 1. The Variants

| | Commit | Build | Isolates |
|---|---|---|---|
| A | `f52037a` (2022-03-07) | the shipped file (`static/build/RetroArch/.retroarch/cores/fceumm_libretro.so`), Ubuntu/Linaro GCC 7.5, already A7 | baseline |
| B | `f52037ad7a558d1e8765d448a34d85569e4ca822` | A7, libretro's flags (effective `-O2`) | GCC 8.3 |
| C | `f52037ad` | B with `-Ofast` forced last | `-Ofast` |
| D | `fb919fb6fa881aaa6279b765d480220579e5c606` (master, 2026-11-22) | as C | the Version bump |

The rows are in `third-party/cores/cores.tsv`; `build-core.sh fceumm <X>` builds one into `third-party/cores/build/out/fceumm/<X>/`, with `compile-lines.txt`, `checks.txt` and `same-as.txt`. Every row's `options` column (#108's column, appended here because #108 had not landed) names `static/configs/Saves/CurrentProfile/config/FCEUmm/FCEUmm.opt`, the Core options Onion ships.

The units each build must carry (`check-core.sh`): `X6502_Run` (the 6502), `FCEUPPU_LineUpdate` (the PPU), `iNESLoad` (cartridges) and `FDSGI` (the disk system). Each function was picked because it is still defined after LTO in all three builds: `FCEUPPU_Loop`, `FDSLoad`, `FCEUPPU_Reset` and `FDSSoundPower` are inlined away in one or more of them.

## 2. What the builds needed

Nothing beyond the recipe as #104 left it: no Makefile workaround, no `!-flag`, no submodule. Points to know:

- **`-fwhole-program` stays on every compile line**, at both commits, as libretro's `classic_armv7_a7` block writes it. It does no harm here: FCEUmm has no offsets probe like PicoDrive's, and the link's version script (`src/drivers/libretro/link.T`) keeps the entry points exported (46 `retro_*` symbols in B; miniretro loads all three).
- **LTO happens at the link** through GCC's linker plugin, as in PicoDrive: the link line has no `-flto`, and the objects carry the `-O` they were compiled with (`.lto_priv` symbols in the Cores).
- **The last `-O` on each compile line:** B `-O2`, from the Makefile's trailing `CFLAGS += -O2 -DNDEBUG` after the block's `-Ofast` (`Makefile.libretro:718` at `f52037ad`, `:719` at HEAD), as the shipped file was built. C and D end with the forced `-Ofast`.
- **C only, no C++:** 302 compile lines at `f52037ad`, 523 at HEAD (the new mappers), no `g++` line. `-static-libgcc -static-libstdc++` are on the link line anyway (the Makefile's GCC ≥ 5 branch).
- **`HAVE_NEON` and `USE_DYNAREC`** are assigned in the block and read nowhere (as the optimising note found): no Variant has a dynarec that the shipped file lacks. NEON paths come from the source instead, and D adds some: a NEON NTSC filter (`src/ntsc/nes_ntsc.h:119`, `__ARM_NEON`), unused because Onion disables that filter, and the image and audio decoders of its HD texture packs, which have work only for a game with a pack installed.

Two lines from B's `compile-lines.txt`, paths shortened, show the order:

```
arm-linux-gnueabihf-gcc-8 -c -osrc/boards/416.o src/boards/416.c ... -Ofast -flto=4 -fwhole-program -fuse-linker-plugin ... -falign-functions=1 -falign-jumps=1 -falign-loops=1 ... -fno-unroll-loops ... -march=armv7ve -O2 -DNDEBUG -fPIC ... -marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard
arm-linux-gnueabihf-gcc-8 -o fceumm_libretro.so -shared -Wl,--version-script=src/drivers/libretro/link.T -Wl,-no-undefined <objects> -static-libgcc -static-libstdc++ -lm -marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard
```

C's and D's lines are the same with ` -Ofast` appended to each, compile and link.

### Options at HEAD

Every key in Onion's `FCEUmm.opt` exists at HEAD with the same values, `fceumm_overclocking = "2x-Postrender"` included, except three.

- **The crop.** HEAD replaced `fceumm_overscan_h` and `fceumm_overscan_v` with four per-edge crops (`fceumm_overscan_h_left`, `_h_right`, `_v_top`, `_v_bottom`), and nothing migrates the old keys. `_h_left` and `_h_right` default to `0`, but **`_v_top` and `_v_bottom` default to `8`** (`libretro_core_options.h:200-237` at `fb919fb6`). Onion sets `fceumm_overscan_v = "disabled"`, which A reads (`libretro.c:1738-1749` at `f52037a`) and D ignores, so on the device RetroArch gives D the declared `8` and D crops 8 lines at the top and 8 at the bottom: 256 × 224 against A's 256 × 240, another blit, scaling and frame. *This section said earlier that every crop defaults to `0` and D crops nothing: wrong. The first screen's matching frames showed only that miniretro answers no value for a key it was not given, so D's crops stayed at their C default, 0.* **D is pinned to `fceumm_overscan_v_top=0` and `fceumm_overscan_v_bottom=0`** (`third-party/cores/pins.tsv`, which the pre-screen and the kit apply), so on the device it runs A's frame. **Shipping D means writing the four per-edge keys as `"0"` into `FCEUmm.opt`** in place of the two dead ones, or every NES game loses 16 lines.
- **`fceumm_zapper_mode = "lightgun"`** is no longer a value at HEAD, which offers `clightgun`, `stlightgun`, `touchscreen` and `mouse` (default `clightgun`). RetroArch falls back to `clightgun`, and `libretro.c:2392-2394` maps an unknown value to the same crosshair light gun, the old `lightgun` renamed. It matters only with a Zapper on a port; no timed scene uses one. Worth a line, and the new value in the `.opt`, when D ships.

Other options new at HEAD run at defaults that reproduce A, so they need no pin: `fceumm_sndrate_hint` (Auto, which asks the frontend and falls back to 48 000 Hz, Onion's `audio_out_rate` and A's fixed rate), the APU filters and tweaks (`fceumm_sndlowpass`, `removetrianglenoise`, `reducedmcpopping`, `sndstereodelay`, all disabled), the expansion-audio volumes (100, which maps to A's mixing), the input-only zapper, Arkanoid and mouse keys, and `fceumm_hdpacks` (enabled, but with no pack in the system folder D outputs RGB565 as A does). `fceumm_palette = "default"` is still a value. B and C are at A's commit and need nothing.

## 3. Checks on every build

`check-core.sh` with the four units, all `ok` (A checked the same way, from the shipped file):

| Variant | CPU (v7 + divide + Virtualization, VFPv4, NEON) | newest GLIBC | GLIBCXX | `libstdc++.so` | units | `TEXTREL` | size | same as |
|---|---|---|---|---|---|---|---|---|
| A | ok (NEONv1 with Fused-MAC) | 2.15 | none | no | all four | no | 1.99 MB | |
| B | ok | 2.7 | none | no | all four | no | 1.51 MB | none |
| C | ok | 2.15 | none | no | all four | no | 1.68 MB | none |
| D | ok | 2.15 | none | no | all four | no | 2.68 MB | none |

Build IDs: B `a24195b9`, C `0562dcc6`, D `30b2f7b2`. A, built with GCC 7.5 and a symbol table, also needs `ld-linux-armhf.so.3`; the rebuilt Cores need `libc` and `libm` only.

**Reproducible:** B, C and D built a second time, from the same clones after `git clean`, came out byte-identical to the first build.

**Built again after #117 on 2026-12-02:** the same Build IDs, every `checks.txt` ends with `end - every check ran`, and every `same-as.txt` is empty.

## 4. Pre-screen in the VM (plumbing)

FCEUmm has no free test cartridge in the repository, so `third-party/cores/nes-rom.sh <out.nes>` writes one: a 24 KB NROM (mapper 0) iNES image with a hand-assembled 6502 program, no game. It shows a tiled background that scrolls one pixel per frame, plays a square wave on pulse 1 whose pitch follows the frame count, and spins in a counting loop. It runs the CPU, the PPU background and the APU, and nothing of a mapper, sprites or the disk system. `.github/scripts/tests/nes-rom.test.sh` checks its header, its three vectors, that the NMI alone points at the handler that scrolls the background and moves the pitch (the IRQ at a lone RTI), that the reset turns the NMI on, and that it is the same file every time.

`screen-core.sh fceumm build/content/synthetic.nes`: 600 frames from boot with Onion's options, then 120 frames from the savestate A dumped at frame 300. Run again after #117 on 2026-12-02: the peak is qemu's own, no longer miniretro's ffmpeg child (about 51.8 MiB for every Variant in the first run). Run again on 2026-12-02 with the pre-screen as the batch's closing audits left it (finding V1, `docs/research/core-tooling-fixes/README.md`, section 11): the three screens below, kept under `build/screen/fceumm/`, every `record_exit` 0, with the verdicts, hashes and instruction counts of the earlier runs.

Without pins, as the first screen ran (`CORES_PINS` naming an empty file; kept as `synthetic.nes.unpinned`):

| Variant | exit | A's savestate | peak memory | guest instructions | frames (every 60th) | audio | checks | verdict |
|---|---|---|---|---|---|---|---|---|
| A | 0 | ok (dumped it) | 22.05 MiB | 2 759 M | `7d211176` | `062f602d` | - | baseline |
| B | 0 | ok | 21.54 MiB | 2 766 M | `7d211176` | `062f602d` | ok | pass |
| C | 0 | ok | 21.61 MiB | 2 729 M | `7d211176` | `062f602d` | ok | pass |
| D | 0 | ok | 22.58 MiB | 2 196 M | `7d211176` | `c471fd77` | ok | pass |

The peaks are GNU time's `%M`, in KiB, shown in MiB (`synthetic.nes.unpinned/screen.csv`: A 22 584, B 22 060, C 22 128, D 23 120).

Run again on 2026-12-02 after the batch's closing audits (finding F1), with D's pins from `pins.tsv`, `fceumm_overscan_v_top=0` and `fceumm_overscan_v_bottom=0`, and once with both given to D as `8`, the default RetroArch would have given it on the device:

| Variant | exit | A's savestate | peak memory | guest instructions | frames (every 60th) | audio | checks | verdict |
|---|---|---|---|---|---|---|---|---|
| A | 0 | ok (dumped it) | 22.05 MiB | 2 759 M | `7d211176` | `062f602d` | - | baseline |
| B | 0 | ok | 21.54 MiB | 2 766 M | `7d211176` | `062f602d` | ok | pass |
| C | 0 | ok | 21.61 MiB | 2 729 M | `7d211176` | `062f602d` | ok | pass |
| D, pinned to 0 | 0 | ok | 22.58 MiB | 2 197 M | `7d211176` | `c471fd77` | ok | pass |
| D at 8, unpinned on the device | 0 | ok | 22.57 MiB | 2 187 M | `b90d2a1a` | `c471fd77` | ok | pass |

The peaks of the four pinned rows are `synthetic.nes/screen.csv`: A 22 584, B 22 060, C 22 124, D 23 120 KiB. D at 8 was given both crops with `--option`, which wins over the pins (`synthetic.nes.crop8/screen.csv`: D 23 116 KiB; A, B and C pass there too).

Pinned, D draws A's ten sampled frames, as in the first screen, where miniretro left the crops at 0. At 8 its sampled frames differ (256 × 224, 16 lines cropped) and it runs about 9.5 M fewer instructions: the drift the pins close on the device. No verdict changed.

No veto against A. A dumped the savestate at frame 300, and B, C and D each loaded it: A's `ok` in the tables says only that it dumped one, since `screen-core.sh` never has A load its own. The frames compared are the ten `screen-core.sh` keeps, one in every 60 (frames 0 to 540), not all 600: all four Variants draw the same ten. In the pinned run D peaks 0.52 MiB above A (536 KiB), well inside the 8 MiB margin. D's audio differs (the APU and the resampler changed between 2022 and 2026) and it runs about 20 % fewer guest instructions on this cartridge; B and C are within about 1 % of A. These are hints about the tooling and a trivial program, not about games: memory is mostly qemu's own.

## 5. What the human ticket must run

The device session (`core-device-session`, #115), with the batch's tooling (#108), measures A against B, C and D on real content, with Onion's options (`2x-Postrender` included, as shipped) and D's two crop pins (section 2), which `bench-kit.sh` puts on every scene line from `third-party/cores/pins.tsv`. The timed scenes are the two #115 names, and no other:

| System | Game | Scene | Why | Needs |
|---|---|---|---|---|
| NES | Super Mario Bros. 3 | World 1-1 | MMC3, the common mapper: sprites and the scanline IRQ | the ROM; a savestate made with A |
| FDS | Zelda no Densetsu | in play | the disk system and its sound channel | the disk image; the FDS BIOS `disksys.rom` in the system folder; a savestate made with A |

As #115 asks of every scene: the savestate is made a few seconds before it, and the 1800 frames must stay inside it.

The FDS BIOS is not redistributable, so the disk system was not run here: only its unit (`FDSGI`) is checked. FCEUmm is a netplay Core for FC. A savestate or netplay refused across builds goes to the release notes, not a veto (#110).

## 6. Acceptance

Not decided here: in #115. The winner is the fastest Variant with at most 0.90 of A's device CPU time (equal-weight geometric mean over the timed scenes), clean video and audio, and peak memory within max(8 MiB, 10 % of A); otherwise A stays.
