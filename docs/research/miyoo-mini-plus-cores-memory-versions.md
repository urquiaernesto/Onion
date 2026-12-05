# Miyoo Mini Plus: cores, background processes, RetroArch and bundled tool versions

Researched 2026-12-01 against the fork's `integration/wave-1` tree and the upstream sources named in each row. Written for the owner of one **Miyoo Mini Plus** (model 354). Nothing here was run on the device. Everything marked **needs measuring** has no primary source that settles it.

Source key: `repo:path:line` is this repository. `gh:` is the GitHub repository named, read through the GitHub API on 2026-12-01. `docs:` is `onionui.github.io/docs/...` (source: `gh:OnionUI/onionui.github.io`, `docs/emulators/*.html`). `lr-docs:` is `docs.libretro.com/library/<core>` (source: `gh:libretro/docs`, `docs/library/<core>.md`).

## Summary

1. **Cores.** No primary source publishes frame-rate numbers for the Mini Plus, so every core pick below follows the core authors' own description of the core, the Onion docs, and the tree's defaults. Onion's defaults are already the cores their authors describe as fast or ARM-oriented: Gambatte, FCEUmm, Beetle Supafaust, PicoDrive, Beetle PCE FAST, PCSX ReARMed, FB Alpha 2012 (Neo Geo and CPS), MAME 2003-Plus, Drastic, and gpSP for GBA (the Onion docs still say mGBA is the GBA default; the tree says gpSP). The cores that are too slow for some content on this device are FBNeo (Onion docs: "beyond the mini for some games"), Beetle PCE accurate (needs about 1900 MHz), SwanStation, and PCSX ReARMed on demanding games without overclock. Section 1 has the table.
2. **Background processes.** The tree already stops everything that is optional when a game starts (`dropbear bftpd filebrowser telnetd smbd`, `runtime.sh:372-379`), and MainUI exits. What is left in a game is `runtime.sh` (parent), `batmon`, `keymon`, `audioserver`, and, if wifi is on, `wpa_supplicant` and `udhcpc`. That is about 11.7 MB RSS of 103 MB, and the CPU cost is near zero by design (both monitors block or sleep). The only safe saving left is wifi: stopping `wpa_supplicant`/`udhcpc` in game would free about 1.9 MB plus an idle radio, and the tree has no hook for it. Stopping `keymon` or `batmon` removes features and saves about 3 MB each. Swap is a 128 MB file on the SD card (`/mnt/SDCARD/cachefile`), turned on at every boot and never turned off.
3. **RetroArch.** The fork builds **1.22.2**, which is also the **latest upstream release** (2025-11-20). The Miyoo build is `OnionUI/RetroArch-patch` (10 patches plus a custom `miyoomini` video/audio/input driver set on top of the `v1.22.2` commit). The limit on upgrading is not the version, it is that those drivers call SigmaStar's `mi_sys`, `mi_gfx` and `mi_ao` libraries from the stock firmware and its audioserver. I found no newer emulator that is demonstrably better on this device than what Onion ships.
4. **Tools.** Every bundled tool is a prebuilt binary under `static/` and 2.5 to 4 years behind. Gaps with real security content for a device on a home network with SSH on: **dropbear 2022.83** (Terrapin, CVE-2023-48795, fixed in 2024.84), **wget's `libustream-ssl` links mbedTLS 2.2.1**, and **BusyBox/kernel** (firmware, not Onion's to change, kernel branch 4.9 ended 2023-01-07). curl, OpenSSL, rsync, jq, 7-Zip, ffmpeg and sqlite3 have newer releases with security fixes, but they only matter when the tool handles untrusted input (see section 4).

---

## 1. Best core per system on this hardware

### 1.0 What the hardware allows

| Fact | Source |
|---|---|
| 2 cores, ARMv7, 103 MB usable RAM, 640x480 framebuffer, software rendering plus the SigmaStar scaler (`MI_GFX`) | measured by the driver (task brief); scaler use: `gh:OnionUI/RetroArch-patch` `src/gfx/drivers/miyoomini/gfx.c:10-11` includes `mi_sys.h`, `mi_gfx.h`; `repo:static/build/RetroArch/RetroArch_Dingux_forMiyooMini.txt:8-9` ("mainly uses hardware 2D graphics engine (MI_GFX)") |
| Top clock on the Mini Plus: 1900 MHz, 1800 recommended | `docs:` FAQ "How to overclock my Miyoo Mini?" (`docs/faq.html`) |
| Overclock is a per-core `cpuclock.txt`; RetroArch honours it during emulation (100 to 2400 MHz accepted) | `repo:static/build/RetroArch/RetroArch_Dingux_forMiyooMini.txt:100-104`; `docs:` FAQ |
| RetroArch runs `video_driver = "sdl_dingux"`, `audio_driver = "oss"`, latency 64 ms, rewind off, run-ahead off, threaded video off | `repo:static/configs/RetroArch/.retroarch/retroarch.cfg:16,27,2931,2953,3033,3091` |
| Tree ships 269 files under `static/build/RetroArch/.retroarch/cores`; the device has 271 | `ls` of the tree vs the brief. **The tree disagrees by 2**; the extra two files are not in the tree (cause not established) |

The CPU part number is not in the brief's facts, so I do not name the core microarchitecture.

### 1.1 Per-system table

"Default" is read from the package's `launch.sh` under `repo:static/packages/Emu/<package>/Emu/<SYS>/launch.sh`. "Ships" is the set of packages under `repo:static/packages/Emu` (verified) and `repo:static/packages/RApp` (expert/optional), plus the `.so` files in `cores/`.

| System | Default (tree) | Other cores Onion ships | Better trade on this device, and why | Status |
|---|---|---|---|---|
| **GB / GBC** | Gambatte (`Emu/Nintendo - Game Boy (Gambatte)/.../GB/launch.sh:7`) | Gearboy, TGB Dual (`RApp/`); mGBA for SGB | **Stay on Gambatte.** `lr-docs:gambatte` calls it accuracy-focused; GB/GBC is cheap enough that Onion's Gambatte (with its Onion palette work, `docs:` GB page) is the documented choice. GBC package has `"useswap":0`. | no measurement needed; no source says Gambatte is slow here |
| **GBA** | **gpSP** (`Emu/Nintendo - GBA (gpSP)/.../GBA/launch.sh:25` `default_core=gpsp`) | mGBA (`cores/mgba_libretro.so`, used for SGB and as the migration fallback in the same script), Mednafen GBA, Meteor, VBA-M, VBA Next (`RApp/`) | **gpSP for demanding games and fast-forward; mGBA when a game misbehaves.** `docs:` GBA page: mGBA "has long provided optimum compatibility", gpSP "is preferable for the most demanding, slow or games requiring a better Fast Forward". mGBA has an option that "optimizes game performance by driving the GBA's CPU less hard" for low-powered hardware (`lr-docs:mgba`, lines 148-150). | **Tree disagrees with docs:** the docs still say mGBA is the default; the tree's default is gpSP. Frame-rate gap: needs measuring |
| **NES** | FCEUmm (`Emu/Nintendo - NES (FCEUmm)/.../FC/launch.sh:7`) | Nestopia (`RApp/`) | **FCEUmm.** Nestopia is described as "cycle accurate" (`lr-docs:nestopia`), so it is the accuracy choice; the NES is light enough that no source says FCEUmm is inaccurate for normal play. | **Tree disagrees with docs:** `docs:` NES page lists `lr-quicknes`, but there is no `quicknes_libretro.so` in the tree's `cores/` |
| **SNES** | Beetle Supafaust (`Emu/Nintendo - SNES (Beetle Supafaust)/.../SFC/launch.sh`) | Snes9x (mainline), Snes9x 2002/2005/2005 Plus/2010, ChimeraSNES (`RApp/`, `cores/`) | **Supafaust first.** Its own doc: "designed to be very fast and reasonably accurate. It is fastest on ARM hardware" (`lr-docs:mednafen_supafaust`, line 10). Fall back to Snes9x 2005/2010 or 2002 only for a game Supafaust cannot hold; those cores "provide more favorable performance thresholds at the cost of accuracy" and libretro says not to use them unless the mainline core is too slow (`lr-docs:snes9x_2005`, `snes9x_2010`, line 12); 2002 is "heavily optimized for ARM" (`lr-docs:snes9x_2002`). Mainline Snes9x is the accuracy option. | which games Supafaust cannot hold at 60 fps, and whether mainline Snes9x holds any heavy-coprocessor game: needs measuring |
| **Mega Drive / Genesis** | PicoDrive (`Emu/Sega - Genesis (PicoDrive)/.../launch.sh`) | Genesis Plus GX (`RApp/`) | **PicoDrive.** "Written having ARM-based handheld devices in mind" and has dynamic recompilers (`lr-docs:picodrive`, lines 10 and 197). GPGX focuses on "accuracy and portability" (`lr-docs:genesis_plus_gx`); use it if a game has a PicoDrive bug. PicoDrive also runs 32X and Sega CD. | accuracy differences per game: needs measuring |
| **Master System / Game Gear** | PicoDrive (`Emu/Sega - Master System (PicoDrive)/.../MS/launch.sh:7`, `GG`) both `"useswap":0` | Genesis Plus GX, Gearsystem (`RApp/`) | **PicoDrive for speed; Gearsystem or GPGX for accuracy.** Gearsystem advertises "very accurate emulation" and "accurate VDP emulation" (`lr-docs:gearsystem`). 8-bit systems are far below the device's limit, so accuracy is affordable here. This is a judgement, not a measurement. | needs measuring only if a game stutters |
| **PC Engine / TurboGrafx-16 (+CD)** | Beetle PCE FAST (`Emu/NEC - TurboGrafx-16 (Beetle PCE FAST)/.../PCE/launch.sh:7`) | Beetle PCE (accurate) (`RApp/NEC - TurboGrafx-16 (Beetle PCE)`) | **PCE FAST by default.** `lr-docs:mednafen_pce`: the accurate core "is a bit slower than the Fast core ... with support for a few extra games that are broken on the Fast core". `docs:` TurboGrafx page: Beetle PCE is full speed with a 1900 MHz overclock, and that page reserves the accurate core to the Miyoo Mini Plus. The tree's own PCE (Beetle PCE) launch script sets an overclock (it contains `cpuclock`, `repo:static/packages/RApp/NEC - TurboGrafx-16 (Beetle PCE)/RApp/beetlepce/launch.sh`). | use accurate core only for a game FAST breaks |
| **SuperGrafx** | Beetle SuperGrafx (`Emu/NEC - SuperGrafx (Beetle SuperGrafx)`) | Beetle PCE | **Beetle SuperGrafx**, as documented (`docs:` SuperGrafx page lists it first). | none |
| **PS1** | PCSX ReARMed (`Emu/Sony - PlayStation (PCSX ReARMed)/.../launch.sh`) | PCSX ReARMed standalone, SwanStation (`RApp/`), `km_duckswanstation_xtreme_amped` core | **PCSX ReARMed**, with overclock for heavy games. Its description: "special optimizations for systems that have an ARM architecture-based CPU", ARM dynarec and NEON GTE (`lr-docs:pcsx_rearmed`; `gh:notaz/pcsx_rearmed` README). `docs:` PS page: "Most of PSX games run at 60 FPS natively on the Miyoo Mini"; the standalone PCSX-ReARMed "offers better performances" but loses auto save states, resume at boot and shortcuts; Duckstation/SwanStation "is slower than PCSX". Rewind and fast-forward "should be disabled". | **Default is too slow for some games** unless overclocked; which ones: needs measuring |
| **Arcade (MAME)** | MAME 2003-Plus (`Emu/Arcade (MAME 2003-Plus)/.../ARCADE/launch.sh`) | MAME 2000, MAME 2003-xtreme, M.B.A. mini, AdvanceMAME, FB Alpha 2012, FBNeo (`RApp/`) | **MAME 2003-Plus.** `docs:` arcade/default page: "Current/modern versions of MAME are not compatible with the Miyoo Minis limited hardware specification which is why MAME 2003Plus has been chosen". MAME 2000 is "the fastest of the libretro cores" but "worst accuracy and compatibility" (`lr-docs:mame2000`). | which romsets exceed 60 fps on 2003-Plus: needs measuring |
| **Arcade (Final Burn)** | FB Alpha 2012 for CPS1/2/3 and Neo Geo (see below) | FBNeo (`RApp/Arcade (Final Burn Neo)`) | **FBA 2012, not FBNeo, on this device.** `docs:` arcade/alt page: FBNeo "has higher hardware expectations (beyond the mini for some games)" and FBA2012 gives "better performance (at the cost of accuracy)". FBNeo's own docs: "FBNeo is slower than old MAME version, because it's more accurate" and it will not take requests to make the core faster (`lr-docs:fbneo`, lines 404, 412). | **FBNeo is the default that is known to be too slow for some games** (Onion's own statement); which: needs measuring |
| **Neo Geo** | FB Alpha 2012 Neo Geo (`Emu/SNK - Neo Geo (fbalpha2012 neogeo)/.../launch.sh`) | GnGeo standalone (`RApp/SNK - Neo Geo (GnGeo)`), NeoCD for Neo Geo CD | **FBA2012 Neo Geo.** The core "exists solely for use with RAM-constrained platforms" (`lr-docs:fbalpha2012_neogeo`), which fits 103 MB. `docs:` Neo Geo page: GnGeo's big-game loading is "a few seconds instead of 45 seconds for kof2000", with a "very good" frame rate; it is a standalone with its own shortcuts. | GnGeo vs the core on frame rate: needs measuring |
| **NDS** | Drastic r2.5.0.4 (`repo:static/packages/Emu/Nintendo - DS (Drastic)/Emu/NDS/drastic_readme.txt`; launch: `launch.sh`) | none (no NDS libretro core ships) | **Drastic.** The launch script already overclocks to 1500 MHz (`launch.sh:38` `cpuclock 1500`), sets `vm.swappiness` to 10 for the run and restores it (`launch.sh:31-33,53`), and stops the audioserver (`launch.sh:12`, via `script/stop_audioserver.sh`). `docs:` NDS page: ported to the Mini by Steward-Fu, first standalone compatible with the Game Switcher. | which games are below 60 fps: needs measuring |
| **Systems whose default is known to be slow** | | | FBNeo (Onion docs). Beetle PCE accurate (needs 1900 MHz, Onion docs). SwanStation (Onion docs, "slower than PCSX"). Onion's rule for the Expert tab includes "When it's slow" (`docs:` Emulators index, "A system is in expert section when"). | per-core frame rates: needs measuring |

### 1.2 Reading this table honestly

- The tree shows which cores Onion ships and which it chose as default. The libretro docs say what each core is designed for. Neither is a benchmark. A defensible claim is "this core is the designed-for-ARM one"; "this core runs at 60 fps on the Miyoo Mini Plus" is only established for what the Onion docs state (most PS1 games at 60 fps; Beetle PCE at 1900 MHz).
- A single, repeatable measurement settles most "needs measuring" rows: run each candidate core on the same save state with RetroArch's FPS display (`fps_show`) and fixed clock, for 60 seconds, and record the minimum and the average. That was not done here.

---

## 2. What runs during a game, and what can be stopped

### 2.1 The process list

Resident memory at the menu, from the brief (RSS, kB; shared pages are counted in each process, so the total over-counts):

| Process | RSS | Started at | Purpose | Cost | In a game? |
|---|---|---|---|---|---|
| `runtime.sh` | 1680 | boot script `repo:static/build/.tmp_update/runtime.sh` | Parent of everything: loops MainUI → game → switcher, `state_change` runs `runifnecessary keymon` and `check_networking` on every transition (`runtime.sh:157-164`). The game is a **child** of it (`runtime.sh:88`, `cmd_to_run.sh`). | Blocked in `wait` | Yes, cannot stop |
| `batmon` | 3192 | `runtime.sh:35` | Reads battery every 15 s (`src/batmon/batmon.h:31`), writes `/tmp/percBat`, logs to sqlite, shows the low-battery red icon (`batmon.c:482-489`). Main loop is `sleep(1)` (`batmon.c:146`). | 1 wake/s; the icon thread wakes every 16 ms **only below the warning threshold** and only draws if brightness ≠ 0 | Yes |
| `keymon` | 3008 | `runtime.sh:84` | Input daemon: poll on `/dev/input` with a 15 s timeout (`src/keymon/keymon.c:49,496`); handles MENU combos (brightness, volume, screenshot, screen recorder, blue-light, quit-to-menu), the power button (sleep/shutdown, `keymon.c:296-312`), the **sleep timer** (`keymon.c:915-921`) and **low-battery autosave** (`keymon.c:930-935`, reads `/tmp/percBat` through `src/common/system/battery.h:20-40`). | Blocks in `poll`; wakes every 15 s | Yes |
| `audioserver` | 1924 | `runtime.sh:217,316,789` via `start_audioserver` (`runtime.sh:915-918`) | Stock Miyoo audio mixer. RetroArch's `oss` driver talks to it through the `libpadsp.so` preload ("AudioFix"). | Idle between buffers | Yes, except Drastic (see 2.3) |
| `wpa_supplicant` (+ `udhcpc`) | 1916 | `update_networking.sh:170-171` when wifi is on | Wifi association and DHCP | Idle; radio stays powered | Yes **if wifi is on**; the tree never stops it during a game |
| `dropbear` | 1748 | `script/network/update_networking.sh` when the SSH toggle is on | SSH | — | **No**: killed at game launch (`runtime.sh:372-379`) |
| `MainUI` | ~90 MB virtual | `runtime.sh:223-226` | Launcher | — | **No**: exits when the game starts (the launch is `cmd_to_run.sh` after MainUI returns, `runtime.sh:238-239`) |

In-game total of the resident set that stays: `runtime.sh` 1680 + `batmon` 3192 + `keymon` 3008 + `audioserver` 1924 + `wpa_supplicant` 1916 = **11720 kB**, about **11.3 %** of `MemTotal` (103360 kB). Dropping the one the tree does not already drop (wifi) is 1916 kB, 1.9 %.

**Already stopped for max performance** (`repo:static/build/.tmp_update/runtime.sh:372-379`): `dropbear bftpd filebrowser telnetd smbd`, unless the user turned on "keep services alive" (`config/.keepServicesAlive`, set from `src/tweaks/network.h:309-311`). They are flagged for restart after the game (`runtime.sh:569`). The CPU governor is reset to `ondemand` after the game (`runtime.sh:220`).

### 2.2 What each candidate stop would cost

| Candidate | Saves | Consequence of stopping | Verdict |
|---|---|---|---|
| `keymon` | ~3.0 MB, 1 wake per 15 s | No hotkeys (MENU combos), **no power-button sleep, no sleep timer, no low-battery autosave, no volume/brightness keys**, no way to quit a game to the menu from the keyboard combo | **Do not stop.** It is also what ends RetroArch cleanly on quit, sleep and low battery (`terminate_retroarch()`, `keymon.c:91,187,237`) |
| `batmon` | ~3.2 MB, 1 wake/s | `/tmp/percBat` stops updating, so `keymon`'s low-battery autosave and the battery readout use a stale value (`battery.h:20-40`); no red low-battery icon; no battery log/play-time stats | Saves the most memory of the five, but costs a safety feature. Optional, user-visible tweak at most |
| `audioserver` | ~1.9 MB | RetroArch in the tree's default setup uses `oss` + `libpadsp`; without the server the `oss` driver falls back to the stock OSS path with fixed sample rates (`gh:OnionUI/RetroArch-patch` `src/audio/drivers/oss_miyoomini.c:68-90`), and the driver notes say the `audioio` driver (direct `MI_AO`) "cannot be used with" the audioserver (`repo:static/build/RetroArch/RetroArch_Dingux_forMiyooMini.txt:55-77`) | Already done for Drastic only. For RetroArch it needs a core-by-core audio test (no silence, no latency change): **needs measuring** |
| `wpa_supplicant` / `udhcpc` | ~1.9 MB, radio idle | No wifi in game: netplay would not work (`script/netplay/*`), nor any network use from a launched app. The tree **expects** them alive: `update_networking.sh` and `stop_audioserver.sh:20-35` handle restarts and a `libpadsp` preload problem, and `runtime.sh:569-575` only restarts services, not wifi | The one real candidate. The tree has no hook for it, and netplay launches games with wifi on, so it would have to be conditional. **Needs measuring** (power draw and any gain) |
| `runtime.sh` | — | It is the parent of the running game; stopping it ends the session | Impossible |

### 2.3 Audioserver and Drastic

`script/stop_audioserver.sh` is the only place where a process is stopped on purpose for a game. It kills `audioserver` and `audioserver.mod` (`stop_audioserver.sh:37-40`), unloads the `libpadsp` preload from `wpa_supplicant` and `udhcpc` so they do not hold `mi_ao` (`:21-34`), and restores the volume and mute level afterwards (`:42-89`). It is sourced by the Drastic launch only (`Emu/Nintendo - DS (Drastic)/Emu/NDS/launch.sh:12`). Drastic opens audio itself (`SDL_AUDIODRIVER=mmiyoo`, `launch.sh:9`).

### 2.4 Is it at the minimum?

For RAM: close. About 11.7 MB stays. The only choices that are not feature losses are wifi (1.9 MB, conditional) and, at the cost of the low-battery safety, `batmon` (3.2 MB). Together that is under 5 % of `MemTotal`, which is the most any core short of RAM would gain.

For CPU: the tree has nothing running hot. `keymon` and `batmon` both block or sleep (`keymon.c:496`, `batmon.c:146`). The brief's `/proc/loadavg` near 4.8 with 90-100 % idle CPU cannot come from these two: load average counts tasks in uninterruptible sleep (state D) as well as runnable ones, and the tree's `suspend()` even lists `'D'` as a state to expect (`keymon.c:98`). **Needs measuring**: `ps -o pid,stat,wchan,comm` and `cat /proc/*/wchan` while at the menu and in a game, to see which tasks sit in D. I found no primary source that explains it.

### 2.5 Swap

| Fact | Source |
|---|---|
| Swap file: `/mnt/SDCARD/cachefile`, 128 MB, made with `dd` + `mkswap` if missing, then `swapon` | `repo:static/build/.tmp_update/runtime.sh:760-769`, called from `init_system` at `:774` |
| It is on the SD card, so every page-out is an SD write | same lines (path `/mnt/SDCARD`) |
| No `swapoff` anywhere in the tree | `grep -rn swapoff` over `static/` and `src/`: no hits |
| `vm.swappiness` is 60 by default (the script's own comment) and Drastic sets it to 10 for the run, then restores it | `repo:static/packages/Emu/Nintendo - DS (Drastic)/Emu/NDS/launch.sh:31-33,53` |
| Each system's `config.json` has `"useswap": 0` or `1` (e.g. GBA 1, Supafaust 1, PCE FAST 1, Gambatte-GBC 0, MS 0, GG 0, Lynx 0) | `repo:static/packages/Emu/*/Emu/*/config.json` line 9 |
| What `useswap` does: **not in the tree.** The key is read by MainUI, which is closed source (`GLOSSARY.md` "MainUI"). I could not find any code in `src/` or `static/` that reads it. | `grep -rn useswap`: only the JSON files |

What this implies: 292 kB of swap in use at the menu is nothing. During a game the kernel pages cold anonymous memory out to the SD card at `swappiness` 60, which can show up as stutter on a slow card. That is only a hypothesis; **needs measuring** with `grep -E 'SwapFree|SwapTotal' /proc/meminfo` and `vmstat 1` during a heavy game. Drastic is the only launcher that lowers swappiness.

---

## 3. RetroArch version and what limits upgrading

### 3.1 Version

| Item | Value | Source |
|---|---|---|
| Fork builds | `RA_SUBVERSION=1.22.2-1`, device reports `Version: 1.22.2` | `repo:Makefile:5`; brief |
| Latest upstream release | **v1.22.2**, published 2025-11-20 | `gh:libretro/RetroArch` releases/latest and `tags` |
| Newer than that | No newer tag. `master` had a commit on 2026-12-01 | `gh:libretro/RetroArch` commits |
| The fork's pinned patch repo | `third-party/RetroArch-patch` at `f9e959f7` (2026-01-17) | `repo:.gitmodules`, `git ls-tree HEAD third-party/` |
| What that pins | `submodules/RetroArch` at `69a4f0ea` = the `v1.22.2` tag commit (2025-11-20) | `gh:OnionUI/RetroArch-patch` `submodules/RetroArch`; `gh:libretro/RetroArch` `git/ref/tags/v1.22.2` |

So the fork is at the latest release, not behind. This working tree has the four `third-party/` submodules checked out empty, so the patch contents below were read from `gh:OnionUI/RetroArch-patch`.

The tree's own `RetroArch_Dingux_forMiyooMini.txt` still says "RetroArch 1.15.0 (dingux build)" (`:1`). **The tree disagrees with itself here**: that text is stale documentation from the original driver author, not the version built.

### 3.2 How it is built

`repo:Makefile:166-177` runs `make` in `third-party/RetroArch-patch` and copies `bin/*` (including `retroarch_miyoo354`) into `RetroArch/`. `runtime.sh:103-106` bind-mounts `retroarch_miyoo354` over `retroarch` on a Mini Plus. The patch repo builds in a container (`aemiii91/miyoomini-toolchain`, `.github/workflows/build.yml`) with an `arm-linux-gnueabihf-gcc` at `/opt/miyoomini-toolchain` (`src/Makefile.miyoomini:1-12`); the brief reports GCC 8.3.0.

### 3.3 What blocks or slows an upgrade

1. **Patch set rebased by hand each release.** 10 patches in `patches/` (video filters, GET_INFO/GET_PATH/pause commands, autoload message, thumbnails, fast-forward state). The Makefile fails the build if one does not apply (`cb4499c8`, "Fail recipe if patch fails"), so each upstream release can break patches. The 1.21.0 and 1.22.2 updates were both committed on 2025-11-29 (`gh:OnionUI/RetroArch-patch` commits).
2. **Custom drivers in `src/`** (`miyoomini.c`, `gfx/drivers/miyoomini/gfx.c`, `audio/drivers/{audioio,oss,sdl_audio}_miyoomini.c`, `input/`) are not upstream code. They link `-lmi_sys -lmi_gfx -lmi_ao -lmi_common` (`src/Makefile.miyoomini:130`), the SigmaStar vendor libraries on the device, and use `MI_GFX_*` for scaling (`gfx.c:34-51`) and `MI_AO_*` for audio (`audioio_miyoomini.c:99-110`). RetroArch's internal driver interfaces change between releases, so these files need porting too.
3. **The audioserver coupling.** The `oss` driver tests whether `libpadsp` has replaced `open` (`oss_miyoomini.c:68-90`); this is firmware-specific and has no upstream equivalent.
4. **Hardware features the build disables**: `HAVE_EGL = 0`, `HAVE_GLSL = 0`, no GPU path (`src/Makefile.miyoomini`). RetroArch's newer GPU-only features cannot be used here.
5. **Cores are built separately** against libretro's API and run under this frontend unchanged; their versions are independent (tree `cores/`).

I found no primary source saying a newer RetroArch would be faster on this device. The frontend is a thin layer next to the core, and the per-frame cost is set by the core plus the scaler.

### 3.4 Newer emulators or cores that might suit the device better

No primary source I could reach shows a core that runs better on the Mini Plus than what Onion ships. Leads only, not claims:

| Lead | What the primary source shows | What is missing |
|---|---|---|
| Steward-Fu `nds`, `ps1`, `gba`, `fc` repositories, pushed 2026-11-29 to 2026-12-01 | `gh:steward-fu/nds` README: "NDS Emulator Based on DraStic Reverse Engineering"; `gh:steward-fu/ps1` is PCSX-ReARMed. These are the Miyoo Mini lineage of what Onion already ships (Drastic r2.5.0.4, PCSX standalone). | No release notes or performance claims, no tagged release. Whether the current builds beat Onion's copies: **needs measuring** |
| Newer libretro cores than the `.so` files in `cores/` | The tree's `.info` files carry no build dates I could compare to upstream core releases in this pass | Core-by-core check against each core's repository release or commit history, not done |
| Heavier systems (Saturn, Dreamcast, N64, PSP) | Onion docs place slow systems in "Expert" (`docs:` Emulators index); none of these appear in the tree | No evidence they run on this CPU |

---

## 4. Bundled tools versus upstream

How each is produced: **every tool below is a prebuilt binary or library checked into `static/`.** Nothing is built from `third-party/` (that holds only RetroArch-patch, SearchFilter, Terminal, DinguxCommander, `repo:.gitmodules`). The repo has no build recipe or source reference for them; `git log` shows only when each was added. BusyBox and the kernel are not in the repo at all: they come from Miyoo's firmware (`grep -rn busybox` hits only `tools/`, `docs/`, `.github/` and a parity note).

"Upstream" dates are the project's own release page or tag listing, read 2026-12-01.

| Tool | On device / in tree | Tree evidence | Added to repo | Latest upstream | Does the gap matter here? |
|---|---|---|---|---|---|
| **curl** | 8.1.0-DEV, OpenSSL/3.2.0, zlib 1.2.8 | `strings` of `bin/curl` → `curl/8.1.0-DEV`; `lib/libcurl.so.4` → `libcurl/8.1.0-DEV`; `lib/libssl.so.3` → "OpenSSL 3.2.0-dev" | `b5595686`, 2023-03-28 "Adding curl 8.1.0-DEV with SSL support" | **8.23.0**, 2026-10-14 (`gh:curl/curl`) | **Some.** curl's published vulnerability list (`https://curl.se/docs/vuln.json`) has 56 entries introduced at or before 8.1.0 and fixed after it (41 Low, 14 Medium, 1 High, by my crude parse of the first affected range). A "-DEV" snapshot is not a release, so exact exposure cannot be stated. Used for scraping and OTA on a home network: low risk, not zero. |
| **OpenSSL** (CLI + libs) | libs "3.2.0-dev"; CLI `bin/openssl` reports **3.1.0 (14 Mar 2023)** | `strings` | `17dc7e98` 2023-06-14 | **4.1.1** (2026-12-01); maintained lines: 3.5.10, 3.6.5, 4.0.4 (`gh:openssl/openssl` releases) | **Tree disagrees with the brief:** the brief's "OpenSSL/3.2.0" is the library curl links; the standalone `openssl` binary is a different, older 3.1.0. The 3.2 line is not among the recent releases of the project. Same exposure as curl: TLS to the outside. |
| **wget** | 17 KB, uclient-based; version not stated in the binary | `bin/wget` needs `lib/libuclient.so`, `libustream-ssl.so`, `libmbedtls.so.10` | `5088ed45`, 2023-03-27 | uclient (OpenWrt) has no tags on the GitHub mirror `gh:openwrt/uclient`; not versioned by number | The TLS library behind it is the real finding: **mbedTLS 2.2.1** (`strings lib/libmbedtls.so.10` / `libmbedcrypto.so.0`), against mbedTLS **4.3.0** (2026-11-16) and the last 2.28 release **2.28.10** (2025-03-24) (`gh:Mbed-TLS/mbedtls`). 2.2.1 is a 2016-era release. **Matters** for anything fetched over HTTPS with wget; curl is the better tool in the scripts. Which scripts call `wget`: not checked. |
| **dropbear** | `v2022.83` (banner `SSH-2.0-dropbear_2022.83-MM`) | `strings` | `285dce19`, 2023-10-17 | **2026.94**, 2026-07-23 (`gh:mkj/dropbear`) | **Yes when SSH is on.** `CHANGES` (https://raw.githubusercontent.com/mkj/dropbear/master/CHANGES) lists the Terrapin protocol flaw CVE-2023-48795 fixed in **2024.84** (line 458), and a series of "Security:" fixes in 2025.88 through 2026.93 (authorized_keys parsing, forced-command bypass, scp). CVE-2025-14282 affects only 2024.84 to 2025.88, so 2022.83 is **not** hit by that one. The `-MM` suffix is a local patch; its origin is not in the repo. |
| **sqlite3** | 3.41.2 (2023-03-22) | `strings` | `5cbe5052`, 2023-10-17 | **3.54.1**, 2026-10-16 (`https://sqlite.org/index.html`) | **No.** The databases are Onion's own (battery log, play activity); no untrusted SQL reaches it. |
| **rsync** | 3.2.7 | `strings` | `99a24024`, 2023-03-28 | **3.5.2**, 2026-11-04 (`https://download.samba.org/pub/rsync/NEWS`) | **Only against untrusted peers.** The 2025 NEWS (3.4.1, 2025-01-16) carries CVE-2024-12084 to 12088 fixes for malicious servers/clients; against your own PC on your own network: no. |
| **jq** | 1.6 | `strings` | `c027a59c`, 2023-04-04 | **1.8.2**, 2026-06-20 (`gh:jqlang/jq`) | **No for the scripts** (they parse Onion's own JSON, e.g. Drastic `launch.sh`). 1.8.2's NEWS lists heap overflow and DoS CVEs that apply only to attacker-supplied JSON. |
| **7-Zip** (`7z`) | 22.01 (2022-07-15) | `strings` | `2bcbbe00`, 2023-03-15 | **26.06**, 2026-11-07 (`gh:ip7z/7zip`, `https://www.7-zip.org/history.txt` says 2026-11-06) | **Low.** Used to unpack Onion's own packages (`repo:Makefile:195-215`) and user ROM archives; history.txt only says "some bugs and vulnerabilities were fixed". Opening a hostile archive is the exposure. |
| **ffmpeg** | `N-110759-gd815584755` (a 2023 git snapshot) | `strings` | `d414814d`, 2023-12-14 | **9.1**, 2026-11-20 (`https://ffmpeg.org/download.html`); also 8.1.4, 6.1.6 maintained | **Only for untrusted media.** Used by the screen recorder and the video player (`repo:static/build/.tmp_update/script/screen_recorder.sh`); a hostile video file is the exposure. `ffplay` is separately dated 2022-11-12 (`546215d5`). |
| **BusyBox** | v1.20.2 (2019-06-02 build) | not in tree; firmware | none | **1.38.0** (2026-05-13, unstable), **1.36.1** (2023-05-19, stable) (`https://busybox.net/`) | Not Onion's to change: part of Miyoo's firmware. Network-facing applets (`udhcpc`, `telnetd`, `httpd`) are the relevant ones; Onion runs `udhcpc` (`update_networking.sh:171`). |
| **Linux kernel** | 4.9.84 `#1136 SMP PREEMPT Wed Jun 28 2023` | not in tree; firmware | none | The 4.9 line ended at **4.9.337** on 2023-01-07 (`https://cdn.kernel.org/pub/linux/kernel/v4.x/`); `kernel.org/releases.json` lists 7.3.7 stable and 6.18.66 as the newest longterm today | Cannot be changed from the SD card; the mi_* drivers and SigmaStar blobs are tied to 4.9. Kernel-level exposure needs local code execution or a network daemon you have not exposed. |

Not looked up: zlib (1.2.8 on the device), OpenSSL's published end-of-support dates for the 3.2 line, which scripts call `wget`.

---

## 5. Open questions that need a measurement on the device

| # | Question | Measurement that settles it |
|---|---|---|
| 1 | Which core is faster per system, and which games fall below full speed (SNES, PS1, arcade, GBA gpSP vs mGBA, PCE FAST vs accurate, FBNeo vs FBA2012, Drastic) | Same save state per core, `fps_show` on, fixed `cpuclock.txt`, 60 s, record min and mean fps; repeat at 1500 and 1800 MHz |
| 2 | Why `loadavg` is 4.8 with 90-100 % idle | `ps -o pid,stat,wchan,comm` and `/proc/*/wchan` at the menu and in a game; count tasks in state D |
| 3 | Real in-game memory: how much of 103 MB is free with each core loaded | `grep -E 'MemFree|MemAvailable|SwapFree' /proc/meminfo` in game for 5 core types |
| 4 | Whether swap is touched in heavy games and whether it causes stutter | `vmstat 1` and `SwapFree` during PS1/Drastic; compare swappiness 60 vs 10 |
| 5 | What `useswap` does in MainUI | Not answerable from the tree (closed source). Toggle the key on one system and watch `SwapTotal`, or accept it as unknown |
| 6 | What stopping wifi (`wpa_supplicant`, `udhcpc`) in game saves in RAM, CPU, and battery | Battery current or percent drop over 30 min, with and without wifi, same core and brightness |
| 7 | Whether RetroArch audio works with the audioserver stopped, per core | Run with `audioserver` killed; check for silence, crackle, and latency with the `audioio` driver |
| 8 | Whether `batmon`'s cost (3.2 MB, 1 wake/s) is visible in a game | A/B run with and without it on a core at the edge of 60 fps |
| 9 | The 2 files in `cores/` on the device that are not in the tree | `ls` the device's `cores/` against the tree and compare names |
| 10 | Whether the standalone `openssl` (3.1.0) or the `3.2.0-dev` libs are what scripts actually call | `grep -rn "openssl\b" static/build/.tmp_update/script` and the `curl` call sites |
| 11 | Whether Steward-Fu's current `nds`/`ps1` builds beat Onion's Drastic r2.5.0.4 and PCSX standalone | Same game, same clock, side by side |
