# gpSP rebuild (#113): builds and pre-screen

The record of ticket #113: gpSP (`gpsp_libretro.so`, Game Boy Advance, Onion's default GBA Core) rebuilt with #104's recipe (`third-party/cores/`, record in `docs/research/picodrive-rebuild/README.md`) in three Variants, checked, and screened in the VM. Started 2026-12-02.

**State on 2026-12-02: builds, checks and the plumbing screen done.** Real games, the device session and the winner are the batch's human ticket (`core-device-session`, #115), section 5.

## 1. The Variants

| | Commit | Build | Isolates |
|---|---|---|---|
| A | `6250979` (2025-11-23, `v1.1.0-6250979`) | the shipped file (`static/build/RetroArch/.retroarch/cores/gpsp_libretro.so`), Debian GCC 8.3, ARMv7 with VFPv3-D16 and no NEON, no LTO | baseline |
| B | `6250979f01db3f9ee5ebca179316e1319f017b48` | A7, libretro's flags (effective `-O3`) | CPU flags and GCC 8.3 (and LTO) |
| C | `6250979f` | B with `-Ofast` forced last | `-Ofast` |
| D | `5819380c2ffb0900219d700a382ee68c464ebb99` (master, 2026-09-19, 51 commits after A) | as C | the Version bump, run at A's audio rate (`D:gpsp_sound_rate=65536`) |

The dynarec is on in every Variant: the `classic_armv7_a7` block sets `HAVE_DYNAREC = 1` and `CPU_ARCH := arm`, and Onion's `gpsp_drc = "enabled"`.

The rows are in `third-party/cores/cores.tsv`; `build-core.sh gpsp <X>` builds one into `third-party/cores/build/out/gpsp/<X>/`, with `compile-lines.txt`, `checks.txt` and `same-as.txt`. Every row's `options` column names `static/configs/Saves/CurrentProfile/config/gpSP/gpSP.opt`, the Core options Onion ships. Make runs at the root with `Makefile`; no submodule is needed.

The units each build must carry (`check-core.sh`), each defined in A and still defined after LTO in B, C and D:

| Unit | What |
|---|---|
| `translate_block_arm`, `translate_block_thumb` | the dynarec's translators, ARM and Thumb state (`cpu_threaded.c`) |
| `execute_arm_translate_internal` | the entry into translated code (`arm/arm_stub.S`) |
| `arm_update_gba_arm` | the stub that leaves translated code for the frame's events (`arm/arm_stub.S`) |
| `update_gba` | the per-line events: timers, DMA, interrupts, the renderer's call |
| `sound_timer` | the direct-sound FIFOs |
| `write_io_register16` | the I/O registers |

`execute_arm_translate` and `update_scanline`, in A, are inlined away by LTO; the C++ renderer's templates (`render_scanline_*`) survive only as `.lto_priv.<n>` or `.constprop.<n>` clones, names not stable between builds, so no renderer unit is checked by name.

## 2. What the builds needed

Nothing beyond the recipe as #104 left it: no Makefile workaround, no `!-flag`. Points to know:

- **The hot path is not compiled by GCC.** Translated GBA code is emitted at run time by `arm/arm_emit.h`, and the glue is the hand-written `arm/arm_stub.S`: the A7 flags and `-Ofast` reach only the C and C++ around them (the translator itself, memory, I/O, sound, the C++ renderer). The research note's expectation stands: a small gain, if any.
- **`-fwhole-program` stays on every compile line**, at both commits, as the block writes it. It does no harm: the assembly stubs and the C share their symbols through the objects, the link's version script (`link.T`) keeps the `retro_*` entry points, and miniretro loads all three builds.
- **LTO happens at the link** through GCC's linker plugin, as in PicoDrive, FCEUmm and Snes9x: the compile lines carry `-flto=4`, the link line does not (176 `.lto_priv` symbols in B and C, 168 in D). A has none: it was not an LTO build.
- **The last `-O`:** B `-O3`, from the Makefile's `OPTIMIZE := -O3 -DNDEBUG` (`Makefile:553` at `6250979f`, `:563` at HEAD), which every compile and the link line put after `CFLAGS` and its `-Ofast`. C and D end with the forced `-Ofast`.
- **Lines:** 24 C and 2 assembly (`bios_data.S`, `arm/arm_stub.S`) compile lines with `gcc`, 2 C++ (`video.cc`, `cpu.cc`) with `g++`, and the link with `gcc`, in each of B, C and D. Every line ends with the recipe's `-marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard` (then ` -Ofast` in C and D); the C lines also carry upstream's own `-march=armv7ve`. `-static-libgcc -static-libstdc++` are on the link line (the block's GCC ≥ 5 branch); no rebuilt Core needs `libstdc++.so`.
- **`platform=miyoomini`** was not used, as the ticket says: it repeats the A7 flags with a `CC` path the recipe lacks, and its `HAVE_NEON` is read by nothing (no NEON source in gpSP).
- **HEAD, by its log** (51 commits after `6250979`): ARM dynarec fixes (`602512d` "BX PC" in ARM mode, `b5774e6` guest flags in the I/O load stub, `7c64ebf` execution from VRAM, `70707ce` bounded host stack on branch exits), I/O read semantics (`340c262`, `5819380`), a sound path rewritten to integers and full 16-bit mixing (`69e86eb`, `3629cbe`, `59485d1`, `20bee6f`), savestate hardening (`6555fa0`, `218d991`, `62431d6`), a selectable RTC clock source, and the JIT cache surviving a failed mapping (`fc4afeb`). `8bcdb4e` stopped adding `-DNDEBUG=1` to every line; `OPTIMIZE` still gives `-DNDEBUG`.

The C line of the dynarec's translator in B's `compile-lines.txt`, include paths removed, shows the order:

```
arm-linux-gnueabihf-gcc-8 -DGIT_VERSION="6250979" -Ofast -flto=4 -fwhole-program -fuse-linker-plugin -fdata-sections -ffunction-sections -Wl,--gc-sections -fno-stack-protector -fno-ident -fomit-frame-pointer -falign-functions=1 -falign-jumps=1 -falign-loops=1 -fno-unwind-tables -fno-asynchronous-unwind-tables -fno-unroll-loops -fmerge-all-constants -fno-math-errno -marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -march=armv7ve -DMMAP_JIT_CACHE ... -DHAVE_DYNAREC -DARM_ARCH -DNDEBUG=1 -fPIC -DFRONTEND_SUPPORTS_RGB565 -O3 -DNDEBUG -Wno-unused-variable -Wno-unused-label -c -o cpu_threaded.o cpu_threaded.c -marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard
arm-linux-gnueabihf-gcc-8 -fPIC -shared -Wl,--version-script=link.T -Wl,--no-undefined -fPIC ... -O3 -DNDEBUG -o gpsp_libretro.so <objects> -lm -static-libgcc -static-libstdc++ -marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard
```

### Options at HEAD

Onion's `gpSP.opt` sets ten keys. `gpsp_save_method` is a dead key at both commits (no such option). Every other key exists at HEAD with the same values. HEAD adds two options. No screen ran both at their declared defaults: the first in effect ran `gpsp_sound_rate` at 65 536 Hz, A's rate and not the declared 32768 (miniretro answers no value, below), with the clock at its default; the final screen pinned both (section 4):

- `gpsp_sound_rate` (`65536` or `32768`), **declared default `32768`** (`8d268a6`): HEAD renders audio at half of A's internal rate unless the `.opt` says otherwise, "halves audio mixing work" by its own description. Option defaults are not what the Variants measure, so **D runs with `gpsp_sound_rate=65536`, A's rate, given to D alone**, as #114 gives Beetle PCE Fast's D Onion's values: a pin of `third-party/cores/pins.tsv`, which the pre-screen gives as `--option D:gpsp_sound_rate=65536` and the kit as the extra `D:gpsp_sound_rate=65536` on every scene line. Then D isolates the Version bump. Without it D would not even be the same Core in the two places: RetroArch answers a key missing from the `.opt` with the declared default, 32768, but miniretro answers no value, and `gpsp_apply_sound_rate` (`libretro/libretro.c:62`) takes no value as 65536. So the first pre-screen below ran D at 65536 by accident, and the device would have run it at 32768. **Shipping D means adding `gpsp_sound_rate = "65536"` to `gpSP.opt`**, or choosing 32768 on purpose, with its own measurement.
- `gpsp_rtc_time_source` (`deterministic` or `system`), **default `deterministic`**: the cartridge clock advances with emulated frames from a base taken at start and is kept in savestates (`b7eede8`, `1e0fe9f`; `gba_memory.c:1522-1529` at `5819380c`), where A's reads the host clock (`time()`, `gba_memory.c:1298`, `:1316` at `6250979f`). RetroArch and miniretro both give D `deterministic`, so the screen and the device agree with each other but not with A. **D is pinned to `system`**, A's behaviour, for parity in any scene that reads the clock; its CPU cost is one `time()` per read of the clock, so it is no matter of timing. Pokémon's clock would stop while the game is off with the default: worth a line in the release notes, or a key in the `.opt`, if D ships.

Both pins are in `third-party/cores/pins.tsv`, which the pre-screen (as `--option D:…`) and the kit (as extras on every scene line) apply without being told.

The rest, checked against both commits' option tables: every other key Onion sets keeps its values, default and reading code; the keys Onion does not set (`gpsp_rtc`, `gpsp_serial`, `gpsp_rumble`, `gpsp_sprlim`) keep their defaults. Not an option, but new at D: when the JIT cache cannot be mapped, D falls back to the interpreter whatever `gpsp_drc` says (`fc4afeb`, `libretro.c:957-959`). A D wildly slower than C on the device would point there. B and C are at A's commit and need nothing.

## 3. Checks on every build

`check-core.sh` with the seven units (A checked the same way, from the shipped file):

| Variant | CPU (v7 + divide + Virtualization, VFPv4, NEON) | newest GLIBC | GLIBCXX | `libstdc++.so` | units | size | same as |
|---|---|---|---|---|---|---|---|
| A | FAIL: VFPv3-D16, no NEON, no divide | 2.7 | none | no | all seven | 729 744 B | |
| B | ok | 2.7 | none | no | all seven | 708 500 B | none |
| C | ok | 2.7 | none | no | all seven | 701 560 B | none |
| D | ok | 2.7 | none | no | all seven | 779 556 B | none |

A's failure describes the shipped file, not a build of this ticket: it is a generic ARMv7 build. Every file, A included, needs only `libc.so.6` and `libm.so.6`.

Build IDs: B `954839b0`, C `ee771d7f`, D `75feebf4`.

**Reproducible:** B, C and D built a second time, from the same clones after `git clean`, came out byte-identical to the first build.

**Built again after #117 on 2026-12-02:** the same sizes and Build IDs, every `checks.txt` ends with `end - every check ran`, and every `same-as.txt` is empty.

## 4. Pre-screen in the VM (plumbing)

The repository has no GBA program, and a freely redistributable test ROM would be a binary from outside, so `third-party/cores/gba-rom.sh <out.gba>` writes one: a 32 KB cartridge with a hand-assembled program, no game. Its header has the fixed byte and a valid checksum and a blank logo, which gpSP's built-in BIOS (`gpsp_bios = "auto"` with no `gba_bios.bin`) and `gpsp_boot_mode = "game"` do not check. The ARM program turns on the 240×160 bitmap mode and a square wave on sound channel 1, then waits for a vertical blank, calls a Thumb loop that fills the screen with a gradient shifted by a count of those waits, changes the tone's pitch and waits again. The fill takes about three frames, so the gradient advances about 20 steps per 60 frames in A's captured frames, not one per frame. It runs the dynarec in ARM and Thumb state, VRAM stores, the bitmap renderer and the PSG; nothing of tiles, sprites, DMA, direct sound or a save chip. `.github/scripts/tests/gba-rom.test.sh` checks its size, header, entry branch, the ARM-to-Thumb call and that it is the same file every time.

`screen-core.sh gpsp build/content/synthetic.gba`: 600 frames from boot with Onion's options, then 120 frames from the savestate A dumped at frame 300. Run again after #117 on 2026-12-02 (the cartridge written to `third-party/cores/build/out/gpsp/content/`): the peak is qemu's own, no longer miniretro's ffmpeg child (about 51.5–51.9 MiB for every Variant in the first run). Run again on 2026-12-02 with the pre-screen as the batch's closing audits left it (finding V1, `docs/research/core-tooling-fixes/README.md`, section 11): the screens below, kept under `build/screen/gpsp/`, on the cartridge in `build/out/gpsp/content/`, every `record_exit` 0, with the verdicts and hashes of the earlier runs.

Without pins, as the first screen ran (`CORES_PINS` naming an empty file; kept as `synthetic.gba.pre-s11`):

| Variant | exit | A's savestate | peak memory | guest instructions | frames (every 60th) | audio | checks | verdict |
|---|---|---|---|---|---|---|---|---|
| A | 0 | ok (dumped it) | 21.27 MiB | 590 M | `dd065f1a` | `32884882` | - | baseline |
| B | 0 | ok | 20.60 MiB | 428 M | `dd065f1a` | `32884882` | ok | pass |
| C | 0 | ok | 20.61 MiB | 428 M | `dd065f1a` | `32884882` | ok | pass |
| D | 0 | ok | 21.71 MiB | 443 M | `dd065f1a` | `32884882` | ok | pass |

The peaks in this section are GNU time's `%M`, in KiB, shown in MiB (`synthetic.gba.pre-s11/screen.csv`: A 21 780, B 21 096, C 21 100, D 22 228).

After the batch's code review (finding S11) the screen ran with D's audio rate given, and once at 32768 to show the option reaches D; since the closing audits both of D's pins come from `pins.tsv` (`gpsp_sound_rate=65536`, `gpsp_rtc_time_source=system`; the cartridge has no clock, so the second changes nothing here). The pinned screen (`synthetic.gba`), and the same with `--option D:gpsp_sound_rate=32768`, which wins over the pin (`synthetic.gba.d32768`):

| Variant | exit | A's savestate | peak memory | guest instructions | frames (every 60th) | audio | checks | verdict |
|---|---|---|---|---|---|---|---|---|
| A | 0 | ok (dumped it) | 21.27 MiB | 590 M | `dd065f1a` | `32884882` | - | baseline |
| B | 0 | ok | 20.61 MiB | 428 M | `dd065f1a` | `32884882` | ok | pass |
| C | 0 | ok | 20.61 MiB | 428 M | `dd065f1a` | `32884882` | ok | pass |
| D, pinned to 65536 | 0 | ok | 21.71 MiB | 443 M | `dd065f1a` | `32884882` | ok | pass |
| D at 32768 | 0 | ok | 21.71 MiB | 428 M | `dd065f1a` | `ba6a0fcf` | ok | pass |

D at 65536 matches D without pins (the same audio as A, the same count to 0.02 %): the first screen had in effect already run D at A's rate. At 32768 the audio differs and D runs about 15 M fewer instructions, the half-rate mixer. No veto either way. The peaks are `synthetic.gba/screen.csv` (A 21 780 KiB, B 21 104, C 21 100, D 22 228; D at 32768, from the other file, 22 228): D peaks 0.44 MiB above A, well inside the 8 MiB margin, and B and C below it.

No veto against A. A dumped the savestate at frame 300, and B, C and D loaded it: A's `ok` in the tables says only that it dumped one, since `screen-core.sh` never has A load its own. The frames compared are the ten `screen-core.sh` keeps, one in every 60 (frames 0 to 540), not all 600: all four Variants draw the same ten (the gradient, checked by eye on frame 300). At A's rate D's audio is A's (mean −12.6 dB, not silence); at 32 768 Hz it differs (`ba6a0fcf` against `32884882`), so this square wave does tell the two rates apart, and only the full-rate run matches A. *This paragraph said earlier that the screen could not tell them apart: that was written from the first screen, which had in effect run D at 65536.* B, C and D run about 25–28 % fewer guest instructions than A; why was not looked into. These are hints about the tooling and a trivial program, not about games: memory is mostly qemu's own.

## 5. What the human ticket must run

The device session (`core-device-session`, #115), with the batch's tooling (#108), measures A against B, C and D on real content, with Onion's options and D's pins (section 2). #115 fixes the timed scene; the others below are optional, as `smoke` lines that are not ranked:

| | Scene | Why | Needs |
|---|---|---|---|
| ⏱ timed, the only one | **Mario Kart: Super Circuit, a race** | affine backgrounds and heavy per-line work on top of the dynarec, the renderer and the mixer; the scene #115 agreed | the ROM; a savestate made with A a few seconds before the race; the 1800 frames must stay in the race |
| 🔥 optional smoke | a busy 2D game in play with many sprites and tile layers (e.g. a Mega Man Zero or Castlevania: Aria of Sorrow stage) | the tile and sprite renderer, DMA | the ROM; a savestate made with A |
| 🔥 optional smoke | a game with streamed direct-sound music (e.g. Golden Sun, a town with music) | the sound mixer HEAD rewrote; listen to D against A | the ROM; a savestate made with A |
| 🔥 optional smoke | a game with a real-time clock (e.g. Pokémon Emerald, outdoors) | the RTC path HEAD changed; D runs it with `gpsp_rtc_time_source=system`, A's host clock | the ROM; a savestate made with A |

**The BIOS:** a `gba_bios.bin` in the system folder when one is available, with its hash recorded, and the same file for every Variant, A included; without one, the built-in BIOS for every Variant, recorded as such (`gpsp_bios = "auto"` takes the file when it is there). Never one BIOS for A and another for a Variant.

**D's pins** (`third-party/cores/pins.tsv`): `gpsp_sound_rate=65536`, so D is timed at A's audio rate, and `gpsp_rtc_time_source=system`, so its cartridge clock follows the host's as A's does. `bench-kit.sh` puts both on every scene line of the kit; nothing to type. If D wins, one more run of D with the scene extra `D:gpsp_sound_rate=32768` (which wins over the pin) tells what the half rate gains, and costs in sound. gpSP is a netplay Core: a refused savestate or netplay against older builds goes to the release notes, not a veto (#113); D loaded A's savestate here.

## 6. Acceptance

Not decided here: in #115. The winner is the fastest Variant with at most 0.90 of A's device CPU time (equal-weight geometric mean over the timed scenes), clean video and audio, and peak memory within max(8 MiB, 10 % of A); otherwise A stays.
