# How Onion's emulators are configured, and what the Mini Plus has that they do not use

Researched 2026-12-02 on branch `research/emulator-config-audit` (from `research/console-2026-12-01`, `e6eda062`), for the Miyoo Mini Plus (model 354). Builds on four notes in this folder and does not repeat them: `compiling-for-the-miyoo-mini-plus-cpu.md` ("CPU note"), `optimising-cores-and-retroarch.md` ("optimising note", with its `.csv`), `miyoo-mini-plus-soc-acceleration.md` ("SoC note"), `miyoo-mini-plus-cores-memory-versions.md` ("cores note"), plus `device-inventory.md`.

Nothing was built and nothing was timed. The device was read over ssh (`deviceModel` 354, Onion v4.4.0.1); nothing on it was changed. **No speed figure in this note is a measurement.** "Estimate" marks arithmetic or reasoning from source code.

## Source key

| Tag | Meaning |
|---|---|
| `repo:path:line` | a file of this repository |
| `pkg:<name>/…` | under `static/packages/Emu/` or `RApp/` |
| `opt:<core>` | `static/configs/Saves/CurrentProfile/config/<core>/<core>.opt` (or `.cfg` where said) |
| `RA-patch:` | `third-party/RetroArch-patch` at `f9e959f7` (RetroArch 1.22.2 in `submodules/RetroArch`) |
| `src:<core> file` | the core's source on GitHub (`libretro/<repo>`), at the commit the shipped binary reports (optimising note 1.1) unless said |
| `bin:` | `strings`/`grep -a`/`dwarfdump` on a shipped binary |
| `device:` | read on the console on 2026-12-02 |

## Summary

1. **No system shows on the driver's device because no Emu package is installed.** The card has `Roms/<SYS>/` folders with games and all 54 Emu and 71 RApp package directories under `App/PackageManager/data/`, but no `/mnt/SDCARD/Emu` and no `/mnt/SDCARD/RApp` (`device:`). Section 1 says how to install them.
2. **The global RetroArch config is already lean** (optimising note 4.3, confirmed equal on the device for the settings listed in section 3). The levers are in a handful of core options, the video scaler choice and the clock.
3. **Three shipped options make the emulated machine faster than the core's default, which costs host CPU:** PCSX ReARMed `psxclock = 70` (default 57), FCEUmm `overclocking = 2x-Postrender` (default off), Genesis Plus GX `overclock = 200%` (default 100%).
4. **DraStic ships with `threaded_3d = 0`**, on a two-core machine, with automatic frameskip of up to 2 frames and the clock raised to 1500 MHz.
5. **RetroArch's `bilinear` scaler setting makes the CPU copy the frame at 1x and leaves all scaling to the 2D engine.** The shipped `bicubic` makes the main thread write 4 to 12 times as many pixels first (section 6.2). The earlier notes compared only bicubic and nearest.
6. **The second core is mostly idle.** Among the default libretro cores only Supafaust splits emulation work across both.
7. Supafaust (default SNES), Gambatte, Genesis Plus GX, SuperGrafx, NGP, WonderSwan and NeoCD are builds without NEON or for ARMv6 and are **outside the eight Cores of spec #3's tickets** (#104–#115).

---

## 1. How Emu packages get installed

| Step | What happens | Source |
|---|---|---|
| Build | `static/packages/{Emu,App,RApp}` are copied to `App/PackageManager/data/`; `common/apply.sh` adds `advcommand.sh` next to every `config.json` | `repo:Makefile:41-44,98-106` |
| First install | `install.sh` runs `packageManager --confirm` once. With `--confirm` it preselects the Verified packages whose ROM folder already holds a matching file, only when nothing is installed and such ROMs exist | `repo:static/dist/miyoo/app/.tmp_update/install.sh:329-335`, `src/packageManager/packageManager.c`, `listActions.h` (`layerToggleAll(0, true)`) |
| Update | `packageManager --confirm --auto_update`: refreshes only packages already installed | same; `apply.h` |
| "Has ROMs" | the package's `config.json` `rompath` is searched (one subfolder deep) for a file in `extlist` | `src/packageManager/fileActions.h` `checkRoms` |
| "Installed" | the package's `Emu/`, `RApp/` or `App/` folders exist on the card; `Roms/` is ignored, so existing ROM folders do not count | `fileActions.h` `checkAppInstalled` |
| Installing | `script/pacman_install.sh` does `cp -rf <package>/* /mnt/SDCARD/`, keeps a user's label and image path, then the icon is applied and `install.sh` runs if present | `src/packageManager/apply.h`, `script/pacman_install.sh` |
| Removing | deletes only the files the package holds; non-empty folders (ROMs) stay | `fileActions.h` `appUninstall` |

**Procedure for the driver's card** (read from the source; not performed):

1. On the console: **Apps → Package Manager**.
2. It opens on **Verified**. Press **X**: with nothing installed and ROMs present, this selects exactly the systems that have ROMs (X again selects all, again none; **Y** undoes the changes on the tab).
3. **L1/R1** changes tab. In **Expert**, do not press X blindly: several packages share one ROM folder (every SNES alternative counts `Roms/SFC`). Select by hand only what has no Verified package; on this card that is `Arduboy (Arduous)` and `Sharp - X68000 (PX68k)`.
4. **START** shows the summary; **A** or START applies.
5. ScummVM: after installing, run **~Import games** inside the ScummVM list (`pkg:SCUMM (ScummVM)/Roms/SCUMMVM/Shortcuts/`); the system lists `.scummvm`, `.target` and `.miyoocmd` files only (`config.json` `extlist`).

ROM folders on the card with files but no package found in the tree: `DOOM`, `QUAKE`, `WOLF3D` (the cores `prboom`, `tyrquake`, `ecwolf` ship; no `static/packages` entry names these folders). How the driver means to launch them is an open question.

## 2. Systems and cores

### 2.1 Verified (`Emu/`), the default core of each

"Build" is the ELF class from the optimising note's CSV: **A7** = VFPv4 + NEON + divide; **v7** = ARMv7, VFPv3-D16, no NEON; **v6** = ARMv6; **v7N** = ARMv7 with some NEON/VFPv4, not the A7 set.

Every RetroArch package's `launch.sh` is `retroarch -v -L <core> <rom>` (`pkg:*/Emu/*/launch.sh`).

| System (folder) | Core, build | Other cores shipped (`RApp/`) |
|---|---|---|
| GB, GBC | gambatte, v7 | Gearboy, TGB Dual |
| SGB | mgba, v7 | |
| GBA | gpsp, v7 (script switches a game to mgba when only an mGBA state exists; per-game override in `.game_config`) | Mednafen GBA, Meteor, VBA-M, VBA Next |
| NES (`FC`), FDS | fceumm, A7 | Nestopia |
| SNES (`SFC`) | mednafen_supafaust, v7 | Snes9x, 2002, 2005, 2005 Plus, 2010, ChimeraSNES |
| Satellaview, Sufami Turbo | snes9x, v7 | |
| MD, MS, GG, 32X, Sega CD | picodrive, v6 | Genesis Plus GX (MD, MS, GG, CD, hacks), Gearsystem (MS, GG) |
| SG-1000 | gearsystem, v6 | |
| PCE, PCE-CD | mednafen_pce_fast, v6 | Beetle PCE |
| SuperGrafx | mednafen_supergrafx, v6 | |
| PS1 (`PSX` → `Roms/PS`) | pcsx_rearmed, A7 | PCSX standalone, SwanStation |
| Arcade | mame2003_plus, v7 | MAME 2000, 2003-xtreme, M.B.A. mini, AdvanceMAME, FB Alpha 2012, FBNeo |
| CPS1, CPS2 | fbalpha2012_cps1/cps2, v7 | FBNeo |
| CPS3, Neo Geo | fbalpha2012_cps3/neogeo, v7N | FBNeo, GnGeo standalone |
| Neo Geo CD, NGP, WonderSwan | neocd, mednafen_ngp, mednafen_wswan: all v6 | |
| NDS | DraStic standalone (`drastic`) | |
| DOS | dosbox_pure, A7 | DOSBox-Pure 0.9.7 |
| ScummVM | scummvm libretro, v7 (a 76 MB `.so`) | ScummVM standalone |
| PICO-8 | fake08, A7 | Fake8 standalone, PICO-8 standalone (user supplies `pico8_dyn`) |
| Amiga, C64, VIC-20, MSX, ColecoVision | puae2021, vice_x64, vice_xvic, bluemsx: v7 | uae4arm (v7N), PUAE xtreme, Frodo, fMSX |
| Virtual Boy, Mega Duck | mednafen_vb, sameduck: v7 | |
| Atari 2600/5200/7800, Lynx, Vectrex, Odyssey2, Intellivision, Channel F, Pokemon Mini, Supervision, ZX Spectrum, TIC-80, CPC, Game & Watch | stella2014, a5200, prosystem, handy, vecx, o2em, freeintv, freechaf, pokemini, potator, fuse, tic80 (v7 or v7N), crocods (A7), gw (v6) | |
| Ports | `Ports Collection` runs each `.port` script | |

There is no N64 core and no N64 package.

`RApp/` adds systems with no Verified package: 3DO, Jaguar, Atari ST/800, PC-98, PC-FX, X68000, Arduboy, Daphne, game engines and others (full list: `ls static/packages/RApp`). `App/` holds tools; the ones that matter for CPU are FFplay and GMU (both set the `performance` governor).

## 3. Global RetroArch configuration

File: `static/configs/RetroArch/.retroarch/retroarch.cfg`. Per-core `.cfg` files override it (`auto_overrides_enable`). The optimising note 4.3 has the table of per-frame settings; here is what each does on this machine, with what that note did not cover. `device:` the 15 keys read on the card (driver, sync, latency, resampler, filter, threading, rewind, run-ahead, compression, logging, overlay, frame delay, command socket) match the repository.

| Setting | Value | What it does on a dual A7 | Verdict |
|---|---|---|---|
| `video_driver` | `sdl_dingux`, replaced at build time by the Miyoo driver | main thread: wait for the 2D engine, NEON scale into a surface, `MI_GFX_BitBlit` + flip. A **separate flip thread** inside `gfx.c` does the wait and `FBIOPAN_DISPLAY` | `RA-patch:patches/00001`, `src/gfx/drivers/miyoomini/sdl_miyoomini_gfx.c:883-962`, `gfx.c:71-101` |
| `video_threaded` | false | this driver already waits and flips on its own thread; whether RetroArch's video thread works with it or helps is untested | leave |
| `video_vsync` | false | flip flags 0: non-blocking; pacing comes from audio | `sdl_miyoomini_gfx.c:859`, `gfx.c:24-31` |
| `video_dingux_ipu_filter_type` | 0 (bicubic) | integer NEON pre-scale to ≥80 % of output, then hardware | section 6.2 |
| `video_smooth` | true | not read by this driver's filter path (it uses the `dingux` setting) | `sdl_miyoomini_gfx.c:1065-1079` |
| `video_scale_integer`, `video_filter`, `video_shader_enable` | false, empty, false | no extra passes. Exception: `mGBA/SGB.cfg` sets the software filter `Scanline2x.filt` for Super Game Boy | `opt:mGBA` |
| `video_frame_delay`, `_auto`, `video_hard_sync` | 0, false, false | a delay would trade headroom for latency | leave |
| `audio_driver` | `oss`; **`sdl`** for PCSX ReARMed, mGBA, MAME 2003-Plus and 2003-xtreme | `oss` writes blocking from the main thread (through the audioserver at the core's own rate); `sdl` fills a FIFO that SDL's audio thread drains | `RA-patch:src/audio/drivers/oss_miyoomini.c`, `sdl_audio_miyoomini.c` |
| `audio_resampler`, `audio_sync`, `audio_rate_control` | `nearest`, true, true | cheapest resampler; audio paces the loop | leave |
| `audio_latency` | 64 | buffer size, not CPU; the audioserver adds its own delay | `repo:static/build/RetroArch/RetroArch_Dingux_forMiyooMini.txt` (audio section) |
| `run_ahead_enabled`, `preemptive_frames_enable` | false | would run the core 2 or more times per frame | leave off |
| `rewind_enable` | false | would serialise state every frame; Onion's PS1 docs say keep it off | leave off |
| `savestate_auto_save`, `_auto_load`, `savestate_file_compression`, `savestate_thumbnail_enable` | true, true, true, false | compression costs CPU only when a state is written or read (every exit and launch). Netplay overrides turn auto-save off | cost on exit **needs measuring**; not a frame cost |
| `menu_driver` | `rgui` | cheapest menu, not drawn in game | leave |
| `threaded_data_runloop_enable` | true | background task thread | leave |
| `network_cmd_enable` | true, forced before every launch | UDP command socket that Onion's features use | needed (`repo:static/build/.tmp_update/runtime.sh:447-457`) |
| `log_verbosity` true plus `-v` in every launch script; `input_overlay_enable` true with no overlay set | | logging and overlay code paths | optimising note 7.2 q7 |

`runtime.sh:372-379` also kills the network daemons before a game (cores note 2).

## 4. Per-core options and overrides

Method: every option below was checked against the core's option table at the pinned commit (`src:`). The four `.opt` files compared by checksum on the device (PCSX, Supafaust, Genesis Plus GX, PicoDrive) are identical to the repository's.

### 4.1 Where Onion is not on the fast side

| Core | Onion | Core default | Meaning | Source |
|---|---|---|---|---|
| PCSX ReARMed | `pcsx_rearmed_psxclock = "70"` | 57 | the core sets `cycle_multiplier = 10000 / psxclock`: 142 instead of 175 cycles per instruction ×100, so the emulated CPU may run about 23 % more instructions per emulated second. Set since the V4 release candidate | `src:pcsx_rearmed frontend/libretro.c:1977-1981`, `libretro_core_options.h` ("Default is 57"); `git log -S` |
| FCEUmm | `fceumm_overclocking = "2x-Postrender"` | disabled | emulates extra scanlines to reduce in-game slowdown | `src:libretro-fceumm src/drivers/libretro/libretro_core_options.h` |
| Genesis Plus GX (RApp) | `genesis_plus_gx_overclock = "200%"` | 100% | doubles the emulated 68000 clock; the option is compiled into the shipped `5cfd336` | `src:Genesis-Plus-GX libretro/libretro_core_options.h`; `bin:` |
| Gambatte | `gambatte_audio_resampler = "sinc"` | `cc` on DINGUX-class builds, `sinc` elsewhere | cosine is the cheaper resampler. Which define the shipped file was built with is not established | `src:gambatte-libretro libretro_core_options.h` |
| MAME 2003-Plus | `sample_rate = "48000"` (= default) | 48000 | 8000 to 44100 offered; sound synthesis cost follows the rate (estimate) | `src:mame2003-plus-libretro src/mame2003/core_options.c` |
| FB Alpha, FBNeo (RApp) | interpolation `4-point 3rd order`, `samplerate = 48000`, `allow-depth-32 = enabled`, `cyclone = disabled` | | highest-order interpolation; 32-bit output allowed; Cyclone off (savestate and compatibility cost, optimising note 1.3) | `opt:FB Alpha`, `opt:FinalBurn Neo` |
| DOSBox-Pure | `cycles = auto`, `cpu_core = auto`, `audiorate = 48000`, `midi = scummvm/extra/Roland_SC-55.sf2` | | `auto` uses the ARM dynarec for protected-mode games (the binary has it); a SoundFont is synthesised in software for MIDI games, and the 3.2 MB file is on the card | `src:dosbox-pure core_options.h` (HEAD, not pinned); `bin:`; `device:` |

### 4.2 Already on the fast side, or nothing worth changing

| Core | Onion's relevant values | Note |
|---|---|---|
| PCSX ReARMed | `drc` enabled, `spu_interpolation` off (default `simple`), `spu_reverb`, `dithering`, `neon_enhancement`, `frameskip` disabled, `async_cd = sync`, `nocdaudio` and `noxadecoding` "enabled" (these mean audio **plays**) | `src:pcsx_rearmed libretro.c:2096-2117`. 12 keys in the file do not exist in the shipped binary (`pad1type`…`pad8type`, `spuirq`, `pe2_fix`, `idiablofix`, `inuyasha_fix`): dead lines |
| Supafaust | `renderer = mt`, emulation on mask `0x2`, PPU on `0x1`, `audio_rate = disabled`, `run_ahead = disabled`, `rgb565` | all the right choices (optimising note 2); these affinities are also the core's defaults |
| Snes9x | `audio_interpolation = gaussian` (default), overclocks off, all blending on | `none`/`linear` would be cheaper and sound different |
| gpSP | `drc` enabled, frameskip disabled | `gpsp_frameskip` auto exists for per-game use |
| mGBA | `idle_optimization = Remove Known`, frameskip off | cores note |
| PicoDrive | `drc` enabled, `renderer = good` (default `accurate`), `sound_rate = 44100` (default), frameskip off | `fast` renderer and 32000/22050 Hz exist; `fast` breaks mid-frame effects (option text) |
| Beetle PCE Fast, PCE, SuperGrafx | `nospritelimit` disabled, `ocmultiplier` 1, frameskip off | cheap already |
| Beetle VB | `cpu_emulation = fast` | |
| VICE x64 | `resid_sampling = fast`, `drive_true_emulation` disabled | |
| PUAE | `cpu_compatibility = normal`, `cpu_multiplier = 0` | not analysed further |
| ScummVM (libretro) | `speed_hack = enabled`; `.cfg` sets `vrr_runloop_enable` | |
| FBA 2012 CPS1/CPS2/Neo Geo | **no `.opt` shipped** (`opt:FB Alpha` belongs to the full FB Alpha core). Sample rate is fixed at 32000 and interpolation hard-coded in source; options are CPU speed, frameskip, low-pass | `src:fbalpha2012_cps1 libretro.cpp:36,2052-2053`, `fbalpha2012_neogeo libretro.cpp:110,2889-2890` (HEAD) |

This corrects the optimising note 4.4: its "FB Alpha 2012 interpolation" row does not apply to the default CPS and Neo Geo cores.

### 4.3 Standalone emulators

| Program | Settings | Source |
|---|---|---|
| **DraStic** | `frameskip_type = 2`, `frameskip_value = 2`, `threaded_3d = 0`, `hires_3d = 0`, `clock_speed = 0`. The binary's own debug data gives the enum NONE 0, MANUAL 1, **AUTO 2**: skip only when slow, at most 2 in a row. Launcher: `cpuclock 1500`, swappiness 10, audioserver stopped. Its SDL2 port draws through `MI_GFX` | `pkg:Nintendo - DS (Drastic)/Emu/NDS/config/drastic.cfg`, `launch.sh`, `drastic_readme.txt`; `bin:` (`dwarfdump` on `drastic`; `MI_GFX_BitBlit` in `libs/libSDL2-2.0.so.0`) |
| **PICO-8 standalone** | `performance`, swappiness 10, `-preblit_scale 3`; `onioncfg.json` asks 1500 MHz (max 1700, min 600). That the hook library applies it is not established (closed binary) | `pkg:PICO-8 (PICO-8 standalone)/…/launch.sh`, `cfg/onioncfg.json` |
| **PCSX standalone** | `performance`. A `.pcsx/pcsx.cfg` ships with threaded SPU on and NEON double-resolution on, but the launcher sets `HOME` to the ROM's folder, so **whether that file is read is not established** | `pkg:Sony - PlayStation (PCSX standalone)/…` |
| **ScummVM standalone**, **GnGeo** | no governor or clock set: they run under `ondemand` | their `launch.sh` |
| **OpenBOR**, **AdvanceMAME**, **Fake8 standalone** | `performance` | their `launch.sh`/`cpufreq.sh` |

## 5. CPU clock

cpufreq offers 400 to 1200 MHz; the menu runs `ondemand` (`device:`). One PLL clocks both cores (SoC note 2.4).

| Path | Clock | Source |
|---|---|---|
| Any RetroArch game | the video driver sets `performance` (1200 MHz) on start and `ondemand` on quit; `runtime.sh` resets it too | `RA-patch:sdl_miyoomini_gfx.c:534-578,791`; `repo:runtime.sh:549` |
| `<config>/<core library name>/cpuclock.txt`, else `./cpuclock.txt` | 100–2400: governor `userspace`, then the PLL is written through `/dev/mem`; no voltage is touched | `sdl_miyoomini_gfx.c:454-575`; SoC note 2.5 |
| Shipped `cpuclock.txt` | lutro 1600; Beetle PCE writes 1900 (Plus) / 1600 (Mini) at each launch. No default core has one; the card holds only lutro's (`device:`) | `opt:lutro`; `pkg:NEC - TurboGrafx-16 (Beetle PCE)/…/launch.sh` |
| DraStic | `cpuclock 1500`. `cpuclock` is Onion's own tool, built from `src/cpuclock/cpuclock.c` and present on the card; this answers the origin left open in optimising note 5 | `src/cpuclock/cpuclock.c`; `device:` |
| Hotkey in game (optional, flag `.cpuClockHotkey`) | steps between 500 and 1800 MHz on the 354 | `repo:src/keymon/keymon.c:365-415` |
| ScummVM libretro, PICO/Fake8, standalones | `echo performance` (redundant where the RetroArch driver follows) | their scripts |
| Ports | `PerformanceMode=1` in a port's script | `pkg:Ports Collection/…/launch_standalone.sh:46` |

## 6. Acceleration actually used

### 6.1 By facility

| Facility | Used | Left unused |
|---|---|---|
| **NEON** | RetroArch (build and Miyoo scalers); PCSX ReARMed's GTE and GPU assembly (SoC note 2.2); DraStic (its changelog lists NEON renderers); A7-built cores can get compiler-generated NEON only at `-O3` and integer loops (optimising note 3.2) | 50 cores v7 without NEON and 18 ARMv6, including most defaults (optimising note 1.4) |
| **ARM assembly / dynarec** | gpSP, PCSX (ari64), PicoDrive SH2 dynarec, DOSBox-Pure dynrec, DraStic | PicoDrive's Cyclone/DrZ80/SVP (spec #3: #104, #107); MAME 2003-Plus Cyclone/DrZ80 (#111); FBNeo Cyclone is an option, off |
| **Hardware divide** | A7-built binaries only (12 of 110) | the rest call a library routine or carry none |
| **Second core** | Supafaust PPU thread; `gfx.c` flip thread (mostly waiting); SDL audio thread for the four cores with `audio_driver = sdl`; the audioserver process; RetroArch task thread | PCSX libretro `r23l` (threads need a newer commit: #105); gpSP, PicoDrive, FCEUmm, MAME, FBA, Snes9x, mGBA (`-DDISABLE_THREADING`) are single-threaded by design (optimising note 2); DraStic `threaded_3d` off |
| **2D engine (`MI_GFX`)** | final scale, rotate and blit of every RetroArch frame; DraStic's SDL port | the share of scaling it does in RetroArch (6.2). Cores cannot call it (SoC note 2.3) |
| **Video/JPEG codec, DIVP** | nothing | nothing an emulator can use (SoC note 1.3) |
| **GPU** | none exists | |

### 6.2 The scaler setting

`sdl_miyoomini_set_output` (`RA-patch:sdl_miyoomini_gfx.c:688-781`) chooses the CPU pre-scale from `video_dingux_ipu_filter_type` (`BICUBIC 0`, `BILINEAR 1`, `NEAREST 2`, `submodules/RetroArch/dingux/dingux_utils.h:35-41`):

- **bicubic** (shipped): integer NEON scale up to at least 80 % of the output size, 3x rounded to 4x horizontally;
- **bilinear**: `scale_xmul = scale_ymul = 1`: a 1x NEON copy, and `MI_GFX_BitBlit` does the whole scale;
- **nearest**: a plain C scaler straight to the output size (optimising note 4.3).

Pixels the main thread writes per frame, computed from that function on a 640×480 screen with the shipped aspect settings (arithmetic, not timing):

| Content | bicubic: surface | bilinear | ratio |
|---|---|---|---|
| GB 160×144, keep aspect | 640×432 | 160×144 | 12x |
| GBA 240×160, keep aspect | 960×480 | 240×160 | 12x |
| SNES 256×224, full screen | 1024×448 | 256×224 | 8x |
| NES 256×240, full screen | 1024×480 | 256×240 | 8x |
| MD 320×224; PS1 320×240 | 640×448; 640×480 | 1x | 4x |
| PS1 640×480 | 640×480 | 640×480 | 1x |

How much CPU time that is, whether the engine's larger read-modify of the bigger surface also costs memory bandwidth, and what the picture looks like with the engine scaling from 1x (expected: softer or unevenly blocky, depending on the engine's filter, which no source states): **needs measuring and looking**.

## 7. Ranked recommendations

Effects are **estimates** unless a source is named. "Config" = `.cfg`, `.opt`, `launch.sh` or `cpuclock.txt` only. Config changes in the repository reach a card only when Onion copies its configs; on the driver's card the same files can be edited by hand, and a per-game option file keeps the experiment narrow.

| # | Change | Kind | Expected effect (estimate) | Risk | Evidence |
|---|---|---|---|---|---|
| 1 | **`video_dingux_ipu_filter_type = "1"`** (bilinear), first as a core override for PS1, SNES, GBA | config | 4–12x fewer pixels written by the emulation thread; largest where the content is small and the core is near its limit. Time saved unknown | softer or blockier picture; no effect on state, accuracy or netplay | 6.2 |
| 2 | **Per-core or per-game clock** for what misses full speed (PS1, SuperFX SNES, Virtua Racing, 32X): `cpuclock.txt` 1500, then 1700 | config | up to the clock ratio, 25–40 %, less if memory-bound | battery and heat; instability or wrong results beyond the chip's limit (the author's note: Plus unstable beyond about 2000; Onion caps its hotkey at 1800); hold power 6 s after a hang | 5; SoC note 2.5 |
| 3 | **PCSX `psxclock` 70 → 57** | config | the emulated CPU's instruction budget drops by about 19 % (57/70), so less dynarec work in busy scenes | games that rely on the 70 setting to avoid their own slowdown run slower in-game; savestate format unchanged. Consider per game | 4.1 |
| 4 | **DraStic `threaded_3d = 1`** | config | moves 3D rendering to the second core in 3D-heavy games | graphical or timing glitches in some games (closed source: not documented in the shipped readme); try per game. Separately, `frameskip_type = 0` shows whether a game needs the skipping | 4.3, 6.1 |
| 5 | **Second rebuild batch after #115:** Supafaust (v7, default SNES), Gambatte, SuperGrafx, NGP, WonderSwan, then Genesis Plus GX, mGBA, NeoCD | rebuild, **not in spec #3's tickets** | instruction set, divide and `-O3`; gain unknown. Reuses #104's recipe | savestate and netplay compatibility per core (optimising note 7.2 q14) | 2.1; optimising note 1.3 |
| 6 | **Spec #3 as planned**: PicoDrive (#104/#107), PCSX threads (#105), FBA 2012, FCEUmm, MAME 2003-Plus, Snes9x, gpSP, PCE Fast (#108–#115) | rebuild, covered | see the tickets. PCSX's newer commit renames and adds options (`psxclock` gains `auto`, three thread options): **re-do `opt:PCSX-ReARMed` with the Version bump** | per ticket | `src:pcsx_rearmed@921faa0 libretro_core_options.h` |
| 7 | **Genesis Plus GX `overclock` → 100%** | config | less emulated CPU work in the RApp GPGX packages | games that slowed on real hardware slow again; PicoDrive (default) is unaffected | 4.1 |
| 8 | **FCEUmm `overclocking` → disabled** | config | fewer emulated scanlines per frame. NES is light, so mainly battery | slowdown returns in games that had it on the original hardware | 4.1 |
| 9 | **Gambatte resampler → `cc`**; **MAME 2003-Plus `sample_rate` 22050/30000 per heavy game**; **PicoDrive `renderer = fast` or lower sound rate per heavy game**; **auto frameskip per game** where nothing else reaches full speed | config | small to moderate | audible or visible quality loss; `fast` breaks mid-frame effects; MAME states may not load across sample rates (not established) | 4.1, 4.2 |
| 10 | **PCSX `async_cd = "async"`** if CHD games stutter on this card | config | fewer stalls on reads (option text), not more speed | more memory use; untested here | `src:pcsx_rearmed libretro_core_options.h:170-182` |
| 11 | Set `performance` (or a clock) in the **ScummVM standalone and GnGeo** launchers if they stutter | config | removes `ondemand` ramping | battery | 4.3 |
| 12 | **FBNeo Cyclone** per user | config | the core's own text says it can help low-end devices | savestates incompatible with the C core; some systems fail | optimising note 1.3 |
| 13 | Remove the dead keys in `opt:PCSX-ReARMed` | config | none on speed; avoids reading them as settings | none | 4.2 |

**Not worth it**

| Idea | Why |
|---|---|
| Rebuild RetroArch for flags | already A7, `-Ofast`, LTO, NEON (CPU note 2.1, optimising note 4.1) |
| `video_threaded`, `video_frame_delay`, run-ahead, rewind, a better resampler | add latency or cost on a machine with no spare main-thread time |
| Offload core work to the 2D engine, codecs or DMA | no libretro interface; physical-address buffers only (SoC note 1.3, 2.3) |
| Turn savestate compression or logging off | no frame cost shown; measure first (q5, q6) |
| Newer GCC, PGO, cache-size parameters | optimising note 3.4–3.6, SoC note 2.1 |
| Replace Supafaust with another SNES core by default | it is the only default using both cores |

## 8. Open questions that need a measurement

Method: optimising note 6.3 (fixed clock, same savestate, process and per-thread CPU time, screenshot).

| # | Question |
|---|---|
| 1 | CPU time and picture for `ipu_filter_type` 0, 1, 2 on GB/GBA, SNES, PS1 320×240 |
| 2 | PCSX at `psxclock` 70 against 57 on Crash Team Racing and Ridge Racer Type 4 (both on the card): host time and in-game speed |
| 3 | DraStic `threaded_3d` 0 against 1, with frameskip off: speed and glitches (the card has no `Roms/NDS`) |
| 4 | Which of the card's heavy titles miss full speed at 1200 MHz, and what 1500/1700 gives; stability of this unit |
| 5 | Exit and launch time with `savestate_file_compression` on and off for a PS1 state |
| 6 | Cost of `-v` logging, overlays and the command socket (optimising note 7.2 q7) |
| 7 | Do `sdl` and `oss` audio differ in main-thread time for the cores that could use either |
| 8 | Memory headroom of the 76 MB ScummVM core and of DOSBox-Pure with the SoundFont (73 MB available idle, `device:`) |
| 9 | Is the PCSX standalone's shipped `pcsx.cfg` read; does PICO-8's hook set 1500 MHz (`cpuclock` with no argument during a game answers the second) |
| 10 | How the driver means to launch `DOOM`, `QUAKE`, `WOLF3D` |

## 9. Not covered

- Option files of the lighter systems (8-bit computers, Atari, handheld oddities) were not checked value by value; neither was PUAE beyond CPU options, nor `config/remaps/` (input only).
- DOSBox-Pure options were read at HEAD, and the FBA 2012 sources at HEAD (no commit in the binaries).
- DraStic, PICO-8 and `libcpt_hook.so` are closed binaries.
- Whether the 12 other A7 or v7N cores use NEON in their hot paths was not read.
