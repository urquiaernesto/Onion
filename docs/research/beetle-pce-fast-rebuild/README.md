# Beetle PCE Fast rebuild (#114): builds and pre-screen

The record of ticket #114: Beetle PCE Fast (`mednafen_pce_fast_libretro.so`, PC Engine and PC Engine CD) rebuilt with #104's recipe (`third-party/cores/`, record in `docs/research/picodrive-rebuild/README.md`) in three Variants, checked, and screened in the VM. Started 2026-12-02.

**State on 2026-12-02: builds, checks and the plumbing screen done, taken again after #117's tooling fixes** (`docs/research/core-tooling-fixes/README.md`: `checks.txt` ends with a last line, memory measured without ffmpeg, a tab-separated matrix). Real games, the device session and the winner are the batch's human ticket (`core-device-session`, #115), section 5.

## 1. The Variants

| | Commit | Build | Isolates |
|---|---|---|---|
| A | `eb57e0c` (2021-12-15) | the shipped file (`static/build/RetroArch/.retroarch/cores/mednafen_pce_fast_libretro.so`), Raspbian GCC 8.3, **ARMv6** with VFPv2 | baseline |
| B | `eb57e0c21f082de9f0ba86f26b3c716a2ed18b14` | A7, libretro's flags (effective `-O2`) | CPU flags and GCC 8.3 |
| C | `eb57e0c2` | B with `-Ofast` forced last | `-Ofast` |
| D | `2e08e70fdb558ad865b738d48ffab5b03c4716e7` (master, 2026-11-27, 193 commits later) | as C | the Version bump |

The rows are in `third-party/cores/cores.tsv` under the core name `mednafen_pce_fast` (the `.so`'s name, which `build-core.sh` and the screen look up); `build-core.sh mednafen_pce_fast <X>` builds one into `third-party/cores/build/out/mednafen_pce_fast/<X>/`, with `compile-lines.txt`, `checks.txt` and `same-as.txt`. Every row's `options` column names `static/configs/Saves/CurrentProfile/config/Beetle PCE Fast/Beetle PCE Fast.opt`, the Core options Onion ships (but see "Options at HEAD": D needs 20 of them under new names). Make runs at the root with `Makefile`; no submodule is needed.

The units each build must carry (`check-core.sh`), each still defined after LTO in A, B, C and D:

| Unit | B and C | D |
|---|---|---|
| the HuC6280 | `HuC6280_Run` | the same |
| the VDC | `VDC_Write` | the same |
| the PSG | `_ZN11PCEFast_PSG5PowerEi` | `PCEFast_PSG_Power` |
| the CD unit | `PCECD_Run` | the same |
| the CD drive | `_Z15PCECD_Drive_Runi` | `PCECD_Drive_Run` |

HEAD converted the whole Core to C (section 2), so D names the PSG and the drive unmangled. The PSG's per-frame `Update` is a stable name in B and C but `.lto_priv.<n>` in D, a name that is not stable between builds; `Power` is defined in all four. The Arcade Card's code survives only as a `.part` clone in D, so it has no unit.

## 2. What the builds needed

Nothing beyond the recipe as #104 left it: no Makefile workaround, no `!-flag`. Points to know:

- **The C++ lines get the A7's `-march` only from the recipe.** The `classic_armv7_a7` block (`Makefile:111`, the same at both commits) puts `-marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard` in `FLAGS`, shared by C and C++, and `-march=armv7ve` in `CFLAGS` only: at `eb57e0c` none of the 24 `g++` compile lines has a `-march`, all 60 `gcc` lines have upstream's. The wrapper appends `-marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard` last to every line. Counted in each `compile-lines.txt`: every line (B and C: 24 `g++` and 60 `gcc` compile lines and the `g++` link; D: 90 `gcc` compile lines and the `g++` link) ends with those flags (then ` -Ofast` in C and D).
- **D has no C++ left.** Between `eb57e0c` and HEAD upstream rewrote the Core in C89 (`190c851`, "convert libretro.cpp -> libretro.c; core is now 100% C", 2026-06-14, and the commits before it: the PSG, the CD unit and drive, the ADPCM, the Arcade Card and the CD access layer). Only the link still runs `g++`. The ticket's "the CD and sound code is C++" holds for A, B and C.
- **The last `-O`:** B `-O2`, from the Makefile's `FLAGS += -O2 -DNDEBUG $(EXTRA_GCC_FLAGS)` after the block's `-Ofast` (`Makefile:640` at both commits), as the shipped file was built. `EXTRA_GCC_FLAGS` is `-funroll-loops`, which comes after the block's `-fno-unroll-loops` and wins: every Variant unrolls loops. C and D end with the forced `-Ofast`.
- **LTO in B, C and D.** The block carries `-flto=4 -fwhole-program -fuse-linker-plugin` at both commits, and LTO happens at the link through GCC's linker plugin, as in PicoDrive and FCEUmm: 177 `.lto_priv` symbols in B, 169 in C, 191 in D. A has none (no LTO, ARMv6).
- **`-static-libgcc -static-libstdc++`** are on every link line (the block's GCC ≥ 5 branch); none of the rebuilt Cores needs `libstdc++.so`.
- **HEAD is a different Core in places**, by its log: the C89 rewrite; libchdr updated with zstd (D is 2.0 MB against B's 0.7 MB, most of it the CHD and zstd code); CDDA and SCSI-FIFO fixes backported from Mednafen 1.32.1 (`75106a8`); a branchless tile and sprite cache decode in the VDC (`1b5aef2`, "~3x faster FixTileCache"); an audit of out-of-bounds writes and determinism (`77b7c2c`); file I/O through the libretro VFS; new options (ADPCM low-pass, ignoring CD EDC errors, default pad types).

Two lines from B's `compile-lines.txt`, flags shortened, show the order:

```
arm-linux-gnueabihf-g++-8 -c -o mednafen/pce_fast/pcecd.o mednafen/pce_fast/pcecd.cpp ... -DARM -Ofast -flto=4 -fwhole-program -fuse-linker-plugin ... -falign-functions=1 -falign-jumps=1 -falign-loops=1 ... -fno-unroll-loops -fmerge-all-constants -fno-math-errno -marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard ... -O2 -DNDEBUG -funroll-loops -fPIC ... -marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard
arm-linux-gnueabihf-g++-8 -o mednafen_pce_fast_libretro.so <objects> -marm -mtune=cortex-a7 -mfpu=neon-vfpv4 -lrt -static-libgcc -static-libstdc++ -fPIC -shared -Wl,--no-undefined -Wl,--version-script=link.T -marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard
```

### Options at HEAD

Onion's `Beetle PCE Fast.opt` sets 25 keys, all of which exist at `eb57e0c`. Upstream renamed 20 of them from `pce_*` to `pce_fast_*` on 2022-01-10 (`ae10991`), four weeks after the shipped commit; the other five (`pce_fast_cdbios`, `pce_fast_cdimagecache`, `pce_fast_frameskip`, `pce_fast_frameskip_threshold`, `pce_fast_palette`) already had the prefix. With the shipped `.opt` D ignores the 20. Under miniretro it then runs on its C globals, which differ from Onion's at least in the visible lines: in the first screen, D drew 256 × 243 frames (lines 0 to 242) where A, B and C drew 256 × 240 (Onion's `pce_initial_scanline = "3"`; D's `setting_initial_scanline` starts at 0, and `Turbo_Toggling` at 1 and `mouse_sensitivity` at 1.0). *Corrected after the batch's options sweep: this said D's defaults differ from Onion's. Under RetroArch on the device they do not: D declares all 20 renamed keys with the defaults Onion's `.opt` sets (`hoverscan` 352, `initial_scanline` 3, `last_scanline` 242, volumes 100, `cdspeed` 1, `ocmultiplier` 1, `mouse_sensitivity` 1.25, `turbo_delay` 3, the switches disabled), and RetroArch answers a missing key with its declared default. The 243-line frames were miniretro's, which answers no value.*

So D is compared with Onion's values under HEAD's names, given to D alone. Every value Onion sets is offered under the new name:

```
D:pce_fast_adpcmvolume=100 D:pce_fast_cddavolume=100 D:pce_fast_cdpsgvolume=100 D:pce_fast_cdspeed=1
D:pce_fast_disable_softreset=disabled D:pce_fast_hoverscan=352 D:pce_fast_initial_scanline=3
D:pce_fast_last_scanline=242 D:pce_fast_mouse_sensitivity=1.25 D:pce_fast_nospritelimit=disabled
D:pce_fast_ocmultiplier=1 D:pce_fast_sound_channel_0_volume=100 D:pce_fast_sound_channel_1_volume=100
D:pce_fast_sound_channel_2_volume=100 D:pce_fast_sound_channel_3_volume=100 D:pce_fast_sound_channel_4_volume=100
D:pce_fast_sound_channel_5_volume=100
D:pce_fast_turbo_delay=3 D:pce_fast_turbo_toggle_hotkey=disabled D:pce_fast_turbo_toggling=disabled
```

They are pins of `third-party/cores/pins.tsv`: the pre-screen gives each as `--option D:<key>=<value>` and the kit puts each on every scene line of #115's matrix as an extra `D:<key>=<value>`, without being told. On the device they change nothing (the same values as D's defaults) and are harmless; in the VM they are needed. New keys at HEAD run at defaults that keep A's behaviour: `pce_fast_default_joypad_type_p1` … `_p5` at `2 Buttons` (A's pads are 2-button), `pce_fast_adpcmlp` disabled (A has no ADPCM low-pass), `pce_fast_cdignoreerrors` disabled. The five keys that kept their names keep their values and defaults (`pce_fast_cdbios` only reordered its list, default `System Card 3`). **Shipping D means rewriting the `.opt` with the new names**, or Onion's settings are silently dropped; RetroArch does not migrate renamed keys.

## 3. Checks on every build

`check-core.sh` with the five units (A checked the same way, from the shipped file):

| Variant | CPU (v7 + divide + Virtualization, VFPv4, NEON) | newest GLIBC | GLIBCXX | `libstdc++.so` | units | size | same as |
|---|---|---|---|---|---|---|---|
| A | FAIL: ARMv6, VFPv2, no NEON | 2.27 | 3.4.21 | FAIL: needs it | all five | 0.65 MB | |
| B | ok | 2.27 | none | no | all five | 0.69 MB | none |
| C | ok | 2.27 | none | no | all five | 0.81 MB | none |
| D | ok | 2.27 | none | no | all five | 2.08 MB | none |

A's two failures describe the shipped file, not a build of this ticket: it is a Raspbian ARMv6 build that links the device's `libstdc++.so.6` and `libgcc_s.so.1`. The rebuilt Cores need `libc`, `libm` and `librt` (B and C also `ld-linux-armhf.so.3`). All four need glibc 2.27, under the device's 2.28.

Build IDs: B `1afdd5fe`, C `b450e006`, D `2f48ea81`.

**Reproducible:** B, C and D built a second time, from the same clones after `git clean`, came out byte-identical to the first build.

**After #117:** B, C and D built again with `build-core.sh` once #117 had landed came out byte-identical once more (sha1 B `151e079a`, C `38b3475e`, D `3e1d9253`). Each `checks.txt` now ends with `end - every check ran` and has no `FAIL`; `screen-core.sh --checks` reads `ok` for all three.

## 4. Pre-screen in the VM (plumbing)

Beetle PCE Fast has no free test program in the repository, so `third-party/cores/pce-rom.sh <out.pce>` writes one: an 8 KB HuCard (one bank, no copier header) with a hand-assembled HuC6280 program, no game. It sets up the VDC for a 256 × 240 picture, the VCE's palette and a background of four tiles, plays a square wave on the PSG's first channel, and on every vertical-blank interrupt scrolls the background one pixel and moves the tone's pitch, while the main loop counts. It runs the CPU, the VDC's background, the VCE and the PSG, and nothing of sprites, the CD unit, the ADPCM or the Arcade Card. `.github/scripts/tests/pce-rom.test.sh` checks its size, its five vectors, that IRQ1 alone points at the handler that scrolls the background and moves the pitch (the other interrupts at a lone RTI), and that it is the same file every time.

`screen-core.sh mednafen_pce_fast build/content/synthetic.pce` with the 20 `--option D:…` of section 2 (since the batch's closing audits the pre-screen reads them from `pins.tsv`): 600 frames from boot with Onion's options, then 120 frames from the savestate A dumped at frame 300.

Taken after #117 (the peak is qemu-arm's own, with no ffmpeg child; `checks` requires the last line). Run again on 2026-12-02 with the pre-screen as the batch's closing audits left it (finding V1, `docs/research/core-tooling-fixes/README.md`, section 11), the figures below (`build/screen/mednafen_pce_fast/synthetic.pce/`, the card written again by `pce-rom.sh` to `build/content/`): every `record_exit` 0, and the verdicts, hashes and instruction counts of the run before.

| Variant | exit | A's savestate | peak memory | guest instructions | frames (every 60th) | audio | checks | verdict |
|---|---|---|---|---|---|---|---|---|
| A | 0 | ok (dumped it) | 25.59 MiB | 1 349 M | `3210999f` | `71053763` | - | baseline |
| B | 0 | ok | 25.01 MiB | 1 767 M | `3210999f` | `71053763` | ok | pass |
| C | 0 | ok | 24.94 MiB | 1 520 M | `3210999f` | `71053763` | ok | pass |
| D | 0 | ok | 22.28 MiB | 1 539 M | `7206ab31` | `71053763` | ok | pass |

The peaks are GNU time's `%M`, in KiB, shown in MiB (`screen.csv`: A 26 204, B 25 608, C 25 540, D 22 812). This note gave them as MB before, the KiB divided by 1000.

Before #117 the same screen read 53.0–53.1 MiB for every Variant (ffmpeg counted) and gave the same exits, savestates, hashes, instruction counts (within 0.01 %) and verdicts.

No veto against A. A dumped the savestate at frame 300, and B, C and D loaded it: A's `ok` in the table says only that it dumped one, since `screen-core.sh` never has A load its own. All four play the same audio. The frames compared are the ten `screen-core.sh` keeps, one in every 60 (frames 0 to 540), not all 600: of those, B and C draw A's exactly; D draws the same nine from frame 60 on, and differs only in frame 0, drawn before the program has written the palette: A's is black, D's near-white (most likely HEAD starts the VCE's palette RAM with other values; not traced). B runs about 31 % more guest instructions than A and C 13 % more, the opposite of the other Cores of the batch; on a program that spins in a two-instruction loop this says more about how the HuC6280's dispatch was compiled than about games, and the device session decides. B, C and D all peak below A (by 0.58, 0.65 and 3.31 MiB), so the max(8 MiB, 10 %) margin is not in play; D, the largest file, peaks lowest.

Run without the renamed keys, D also passes (exit 0, A's savestate loaded, the same audio), but with 243-line frames (section 2): run again with `CORES_PINS` naming an empty file (`synthetic.pce.unpinned`), D is 22.27 MiB and 1 538 M, its frames `e5bfb836`, all ten sampled ones unlike A's; B and C pass as above.

## 5. What the human ticket must run

The device session (`core-device-session`, #115), with the batch's tooling (#108), measures A against B, C and D on real content, with Onion's options, and D's 20 renamed keys as `D:` extras on every scene line, which `bench-kit.sh` adds from `pins.tsv`. The timed scenes are the two #115 names, and no other:

| System | Game | Scene | Why | Needs |
|---|---|---|---|---|
| PC Engine | Air Zonk | stage 1 | the HuC6280, the VDC's sprites and scrolling background (HEAD's rewritten tile cache decode), the PSG | the ROM; a savestate made with A |
| PC Engine CD | Rondo of Blood | in play, with its CD music audible | the CD unit and drive, CDDA, ADPCM, and CHD or CUE reading | the disc image; the System Card 3 BIOS `syscard3.pce` in the system folder; a savestate made with A |

As #115 asks of every scene: the savestate is made a few seconds before it, and the 1800 frames must stay inside it. The CD music is judged by ear on the device, for every Variant.

The CD BIOS is not redistributable, so the CD was not run here: only its units (`PCECD_Run`, `PCECD_Drive_Run`) are checked. PCE Fast is a netplay Core for PCE. D loaded A's savestate on the synthetic card; if it refuses one on a real game, its scene starts from a savestate made with D at the same point (`D:state=<file>`). A savestate or netplay refused across builds goes to the release notes, not a veto (#114).

## 6. Acceptance

Not decided here: in #115. The winner is the fastest Variant with at most 0.90 of A's device CPU time (equal-weight geometric mean over the timed scenes), clean video and audio, and peak memory within max(8 MiB, 10 % of A); otherwise A stays. If D wins, it ships with the `.opt` rewritten under HEAD's key names.
