# MAME 2003-Plus rebuild (#111): builds and pre-screen

The record of ticket #111: MAME 2003-Plus (`mame2003_plus_libretro.so`) rebuilt with #104's recipe (`third-party/cores/`, record in `docs/research/picodrive-rebuild/README.md`) in five Variants, two of them with the ARM-assembly 68000 (Cyclone) and Z80 (DrZ80), checked, and screened in the VM. Started 2026-12-02.

**State on 2026-12-02: builds, checks, the Cyclone/DrZ80 check and the plumbing screen done.** Real games, the device session and the winner are the batch's human ticket (`core-device-session`, #115), section 6.

## 1. The Variants

| | Commit | Build | Isolates |
|---|---|---|---|
| A | `4bdef31` (2022-11-01) | the shipped file (`static/build/RetroArch/.retroarch/cores/mame2003_plus_libretro.so`), Debian GCC 8.3, ARMv7 with VFPv3-D16 and no NEON, stripped | baseline |
| B | `4bdef315910ab4e1c547a19e1efa04ef0f655ef9` | A7, libretro's flags (effective `-O2`) | CPU flags and GCC 8.3 |
| C | `4bdef315` | B with `-Ofast` forced last | `-Ofast` |
| D | `86b12a842ebc229e4ba8cbe3afa363f9eea5d607` (master, 2026-11-30, frozen) | as C | the Version bump |
| E | `86b12a84` | D with `USE_CYCLONE=1 USE_DRZ80=1` | ARM-assembly CPU cores (against D) |
| F | `4bdef315` | C with `USE_CYCLONE=1 USE_DRZ80=1`, unpatched | ARM-assembly CPU cores at the pin (against C) |

The rows are in `third-party/cores/cores.tsv`; `build-core.sh mame2003_plus <X>` builds one into `third-party/cores/build/out/mame2003_plus/<X>/`, with `compile-lines.txt`, `checks.txt` and `same-as.txt`. Every row's `options` column names `static/configs/Saves/CurrentProfile/config/MAME 2003-Plus/MAME 2003-Plus.opt`, the Core options Onion ships (#108's `core-options.sh`). Make runs at the root with `Makefile`; no submodule is needed. E and F must define `CycloneRun` and `DrZ80Run`, B, C and D `m68000_execute` and `z80_execute`.

**Every Variant runs with `mame2003-plus_cyclone_mode=default` given explicitly**, a pin for `all` in `third-party/cores/pins.tsv`: the pre-screen gives it as `--option` and the kit as an extra of every scene line, without being told. Onion's `.opt` has no such key, and a frontend that does not answer it leaves the mode to whatever the Core does without the option; the explicit value makes every Variant run the same, known mode. A to D are built without `HAS_CYCLONE`/`HAS_DRZ80` and ignore the key.

### What `default` does, and the pin's defect

With `default`, the Core looks the game up in `src/mame2003/frontend_list.h` and picks the ASM cores per game: `sf2` mode 3 (Cyclone and DrZ80), `dino` mode 1 (Cyclone only), at both commits. Then it rewrites the machine's CPU types:

- **HEAD** (`src/mame2003/mame2003.c:1773-1846`): `if (*type==CPU_Z80)`, and logs `Replaced CPU_CYCLONE` and `Replaced Z80` (or `Replaced Z80 sound (CPU <n>)` for mode 4/5).
- **The pin** (`4bdef31:src/mame2003/mame2003.c:1663-1712`): `if (type==CPU_Z80)` compares the pointer, never the type, so **DrZ80 never replaces a Z80 at the pin**, neither in full nor as the sound CPU. GCC says so on F's build: `mame2003.c:1693:15: warning: comparison between pointer and integer` and the same at `:1707` (`make.log`); E's build has no such warning. Cyclone works at both. The pin's option values also map differently (`default` is 1 there, 6 at HEAD); both end in the per-game list.

So F is "C plus Cyclone": its DrZ80 code is linked and never used.

## 2. What the builds needed

Nothing beyond the recipe as #104 left it: no Makefile workaround, no `!-flag`, no patch. Each build took 4 to 8 minutes in colima's VM. Points to know:

- **`-fwhole-program` did not break this build.** It is on every compile line of the `classic_armv7_a7` block at both commits, but MAME 2003-Plus has no build-time probe like PicoDrive's `mkoffsets.sh`, and the link's version script (`link.T`) keeps the libretro entry points exported: `nm -D` lists 48 defined `retro_*` functions in B. The ticket's fallback (`!-fwhole-program`) was not needed.
- **The last `-O`:** B `-O2`, from the Makefile's `CFLAGS += -O2 -DNDEBUG` after the block's `-Ofast` (`Makefile:826` at the pin, `:876` at HEAD). C to F end with the forced `-Ofast`. The link line (`$(LD) $(LDFLAGS)`) carries no `-flto` in any Variant, and no `-O` in B; in C to F it ends with the flags the recipe's wrapper forces, `-Ofast` among them (`compile-lines.txt`). GCC's linker plugin runs LTO on the slim objects, as in PicoDrive.
- **HEAD adds `-ffp-contract=off`** (`Makefile:851`) to every C line of D and E, before the trailing `-O2` and the forced `-Ofast`; `-Ofast` does not turn contraction back on. It stays as upstream has it (the ticket).
- **The ASM cores at the pin** are prebuilt files in the tree: `cpu/m68000_cyclone/cyclone.s` and `cpu/z80_drz80/drz80.s`, assembled by `%.o: %.s` with `$(CC) $(CFLAGS)`. HEAD has `cyclone.S` (preprocessed, through make's built-in `%.o: %.S` rule) and the same `drz80.s`. `USE_CYCLONE=1 USE_DRZ80=1` on make's command line is all it takes at both commits: `Makefile.common` adds `-DHAS_CYCLONE=1 -DHAS_DRZ80=1` and the sources.
- **C only.** MAME 2003-Plus is C; the block's `-static-libgcc -static-libstdc++` are on the link line, and no Core needs `libstdc++.so`.

One compile line of B, flags shortened, shows the order:

```
arm-linux-gnueabihf-gcc-8 -c -o src/mame2003/mame2003.o src/mame2003/mame2003.c -Ofast -flto=4 -fwhole-program -fuse-linker-plugin ... -falign-functions=1 -falign-jumps=1 -falign-loops=1 ... -fno-unroll-loops -fmerge-all-constants -fno-math-errno -marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard -march=armv7ve ... -O2 -DNDEBUG ... -DHAS_M68000=1 ... -marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard
```

## 3. Checks on every build

`check-core.sh`, with `CycloneRun DrZ80Run` for E and F and, since the batch's code review (finding S9), `m68000_execute z80_execute` for B, C and D, the C 68000 and Z80 cores E and F replace (`m68k_execute`, the 68000's other entry, does not survive LTO in C and D). A checked the same way, from the shipped file:

| Variant | CPU (v7 + divide + Virtualization, VFPv4, NEON) | newest GLIBC | GLIBCXX | `libstdc++.so` | units | TEXTREL | size | same as |
|---|---|---|---|---|---|---|---|---|
| A | FAIL: VFPv3-D16, no NEON, no divide | 2.4 | none | no | no Cyclone, no DrZ80 | no | 25.0 MB (stripped) | |
| B | ok | 2.4 | none | no | `m68000_execute z80_execute` | no | 31.3 MB | none |
| C | ok | 2.15 | none | no | `m68000_execute z80_execute` | no | 32.7 MB | none |
| D | ok | 2.17 | none | no | `m68000_execute z80_execute` | no | 38.1 MB | none |
| E | ok | 2.17 | none | no | `CycloneRun DrZ80Run` | yes | 38.8 MB | none |
| F | ok | 2.15 | none | no | `CycloneRun DrZ80Run` | yes | 33.7 MB | none |

A's CPU failure describes the shipped file, not a build of this ticket. The rebuilt Cores are not stripped, so they are larger than A; the device loads only what it touches. As in PicoDrive, the ARM assembly is not position-independent: E and F carry `TEXTREL`, and the pages it relocates are copied on write.

Build IDs: B `e0bafa53`, C `88592dff`, D `93ab1fd3`, E `f34ef891`, F `81b0aded`. Every Variant built once; a second, reproducibility build was not run for this ticket. B, C and D built again with their units on 2026-12-02: byte-identical to the first builds, every check `ok`.

**Built again after #117 on 2026-12-02:** the same sizes and Build IDs, so the first build is reproduced; every `checks.txt` ends with `end - every check ran`, and every `same-as.txt` is empty.

## 4. The Cyclone/DrZ80 check

No sf2 or dino romset was at hand, and none is redistributable. `third-party/cores/mame-romset.sh <driver.c> <game> <out.zip>` makes a synthetic one: every file the game's `ROM_START` block asks for, with its name and size, filled with zeros (tested in `.github/scripts/tests/mame-romset.test.sh`). MAME 2003-Plus loads it with warnings only (wrong checksums, `src/common.c`), which Onion's `skip_warnings = enabled` skips, so the driver starts and the Core sets the machine up as it would for the real game. The ROM lists of `sf2` and `dino` are the same at both commits (`src/drivers/cps1.c`).

What each Variant logged in its 600-frame run (`run.log`), with `cyclone_mode=default`:

| Variant | sf2: `Replaced CPU_CYCLONE` | sf2: `Replaced Z80` | dino: `Replaced CPU_CYCLONE` | verdict |
|---|---|---|---|---|
| A to D | no (not built in) | no | no | - |
| E | yes | yes | yes | **passes** |
| F | yes | **no** | yes | **fails**: excluded from timing |

E also logs `frontend_list match {"sf2", 3 }` and `{"dino", 1 }`. The runs after #117 and after the closing audits (section 5) logged the same, and F's `make.log` still has the two warnings. F fails exactly as the pin's defect predicts (section 1). Per the ticket, F stays built and screened but is **not timed on the device**. Its row in `cores.tsv` says `no` in the `timed` column, so `bench-kit.sh mame2003_plus` leaves it out of the kit and refuses it by name.

This checks which CPU cores the Core picks, from the driver. It does not check that Cyclone and DrZ80 run these games correctly: zeros are no program. That needs the real games (section 6).

## 5. Pre-screen in the VM (plumbing)

`screen-core.sh mame2003_plus <synthetic romset> --option mame2003-plus_cyclone_mode=default`: 600 frames from boot with Onion's options, then 120 frames from the savestate A dumped at frame 300. Both games were run through #108's merged tooling, and before it through #104's with the same options passed one by one: the same exits, verdicts, hashes and instruction counts (to a few hundred instructions). Run again after #117 on 2026-12-02, with the synthetic romsets in `third-party/cores/build/out/mame2003_plus/content/`: the same exits, verdicts and hashes. The peak is qemu's own, no longer miniretro's ffmpeg child, but qemu already sat above it for this Core, so the peaks moved by about 0.5 MiB or less (F on sf2 by about 2 MiB). Every count is 16–20 M lower than before, A's included (under 1 %). Not verified; the likely causes are that the runs before had miniretro's reset after loading, which #109 took out of the pre-screen (`docs/research/fbalpha2012-rebuild/README.md`), and #117's split of the runs (the instruction-count run now records the audio and dumps no frames).

Run again on 2026-12-02 with the pre-screen as the batch's closing audits left it (finding V1, `docs/research/core-tooling-fixes/README.md`, section 11), the figures below (`build/screen/mame2003_plus/`): the same exits, savestates, verdicts and hashes, every `record_exit` 0, instruction counts within 0.05 % and peaks within 0.2 MiB of the run before.

sf2:

| Variant | exit | A's savestate | peak memory | guest instructions | frames (every 60th) | audio | checks | verdict |
|---|---|---|---|---|---|---|---|---|
| A | 0 | ok (dumped it) | 66.91 MiB | 4 264 M | `2fc703e8` | `2b1f63df` | - | baseline |
| B | 0 | ok | 62.16 MiB | 4 081 M | same | same | ok | pass |
| C | 0 | ok | 62.48 MiB | 4 042 M | same | same | ok | pass |
| D | 0 | refused | 66.62 MiB | 3 399 M | same | same | ok | pass; release note: refused A's savestate |
| E | 0 | refused | 66.14 MiB | 2 264 M | same | same | ok | pass; release note: refused A's savestate |
| F | 0 | refused | 62.77 MiB | 3 035 M | same | same | ok | pass; release note: refused A's savestate |

dino:

| Variant | exit | A's savestate | peak memory | guest instructions | verdict |
|---|---|---|---|---|---|
| A | 0 | ok (dumped it) | 64.00 MiB | 3 469 M | baseline |
| B | 0 | ok | 60.97 MiB | 3 369 M | pass |
| C | 0 | ok | 61.37 MiB | 3 324 M | pass |
| D | 0 | refused | 63.54 MiB | 2 734 M | pass; release note: refused A's savestate |
| E | 0 | refused | 63.32 MiB | 1 894 M | pass; release note: refused A's savestate |
| F | 0 | refused | 61.33 MiB | 2 486 M | pass; release note: refused A's savestate |

The peaks are GNU time's `%M`, in KiB, shown in MiB (`screen.csv`: sf2 A 68 512, B 63 652, C 63 976, D 68 216, E 67 724, F 64 280; dino A 65 536, B 62 432, C 62 840, D 65 060, E 64 840, F 62 804). This note gave them as MB before, the KiB divided by 1000.

No veto against A: every Variant runs to the end and peaks below A, so the max(8 MiB, 10 %) margin is not in play. A dumped the savestate at frame 300; B and C loaded it: A's `ok` in the tables says only that it dumped one, since `screen-core.sh` never has A load its own. The frames compared are the ten `screen-core.sh` keeps, one in every 60 (frames 0 to 540), not all 600: every Variant draws the same ten, all blank, and the same audio. D, E and F refuse A's savestate: D and E are a newer Core, and F's 68000 state is Cyclone's, not the C core's. That is a release-note line, not a veto; their scenes on the device start from savestates made with each of them. The instruction counts run on zeros, not a game: they say the tooling works and the ASM cores are in the loop, nothing about speed.

## 6. What the human ticket must run

The device session (`core-device-session`, #115), with the batch's tooling (#108), measures A against B, C, D and E (not F, section 4) on real content, with Onion's options and `mame2003-plus_cyclone_mode=default` as an extra for every Variant (the pin, which `bench-kit.sh` adds). The timed scenes are the two #115 names, and no other:

| Game | Scene | Why | Needs |
|---|---|---|---|
| Street Fighter II (`sf2`, CPS1) | a fight | 68000 and Z80: E runs Cyclone and DrZ80 | MAME 2003-Plus's own `sf2` set; a savestate made with A, one made with D, one made with E |
| Cadillacs and Dinosaurs (`dino`, CPS1, QSound) | stage 1 | 68000 on Cyclone, the QSound Z80 kept on the C core | MAME 2003-Plus's own `dino` set; savestates as above |

As #115 asks of every scene: the savestate is made a few seconds before it, and the 1800 frames must stay inside it, with the same input for every Variant where the scene needs one.

**Options at HEAD (D and E), from the batch's options sweep; no pin is needed.** Onion's `mame2003-plus_cpu_clock_scale = "default"` is a dead key at `86b12a84`, which names one key per game and CPU (`mame2003-plus_<game>_cpu_clock_scale[_N]`, `core_options.c:1564-1570`) with the default `100`, a 1.0 clock as A's `default`; miniretro answers nothing and the scale stays unused, also 1.0. `mame2003-plus_deadzone` is gone at HEAD; it only touched the analog deadzone, and Onion's input is digital. New options Onion does not set: `mips_dynarec`, `adsp_dynarec` and `sh3_dynarec` default to enabled but switch on only for Killer Instinct, CarnEvil, San Francisco Rush and CV1000 drivers (`core_options.c:1605-1630`); `sh2_dynarec` and `stv_video_threads` default to A's interpreter and one thread; `tx1_screens` and `input_toggle` touch neither scene. `sf2` and `dino` are CPS1 games, which none of the recompilers touches, so they need no pin; a Seattle, Killer Instinct or CV1000 game, which #115 does not time, would need D and E pinned to `mame2003-plus_mips_dynarec=disabled`, `mame2003-plus_adsp_dynarec=disabled` and `mame2003-plus_sh3_dynarec=disabled` in `pins.tsv`, to run the interpreter as A does. No other key Onion sets changes name, values or default between `4bdef315` and `86b12a84`.

*Found by `third-party/cores/options-drift.sh` (2026-12-02, the retrospective of `cores-1`): four keys of Onion's `MAME 2003-Plus.opt` are read by no Variant, A included (A is `4bdef315`): `mame2003-plus_analog`, `mame2003-plus_dcs_speedhack`, `mame2003-plus_machine_timing` and `mame2003-plus_mouse_device`. No source file of either commit names them; the DCS speed hack is a C global fixed on (`src/sndhrdw/dcs.c:18`), and the x-y input is read from `mame2003-plus_xy_device`. They change nothing between Variants; they are recorded as intended in `options-drift.tsv`.*

**Gates before timing E, on the device or in the VM with the real romsets:** `sf2` must log `Replaced CPU_CYCLONE` and `Replaced Z80`, `dino` `Replaced CPU_CYCLONE` (`screen-core.sh` writes each run's log to `run.log`; on the device, RetroArch's log). A game that works on A and breaks on E (picture, sound, a hang) vetoes E. A refused savestate or netplay against older builds goes to the release notes, not a veto.

## 7. Acceptance

Not decided here: in #115. The winner is the fastest Variant with at most 0.90 of A's device CPU time (equal-weight geometric mean over the timed scenes), clean video and audio, and peak memory within max(8 MiB, 10 % of A); otherwise A stays.
