# What `Amiga500/Onion` (RedOnion) changed about Onion's interface and boot

Research into prior art for a possible follow-up effort: replacing MainUI and Onion's boot sequence. It records facts about another fork of Upstream. It makes no recommendation.

- **Date**: 2026-11-29
- **Subject**: `https://github.com/Amiga500/Onion`, default branch `release/4.5.0` at `89510932` (committed 2026-11-23). Unless a line says otherwise, every `path` below is in that tree and every short SHA is a commit of that repository.
- **Compared against**: `upstream/main` at `07505ea5`, the Base.
- **Sources**: a blobless clone of the repository (code and git history), `gh api` for repository metadata, releases, issues and pull requests. Nothing was built or run. No secondary write-ups were used.
- **Two kinds of statement**: "the source shows" means I read it in the code or the history. "It claims" means it is written in a README, a doc, a commit message or an issue and I did not verify it.

## Answer in short

- **It is called RedOnion** (formerly OnionPlus). It forked from the same commit as the Base, `07505ea5`, and its default branch is 444 commits ahead and 0 behind.
- **It replaces MainUI with a third party's open-source launcher, Open MainUI**, written by `robcodedev` in **C11 on SDL 1.2**. RedOnion does not author the launcher: it vendors it as a git subtree in `third-party/open-mainui` and adds packaging glue.
- **The replacement is a drop-in at the file level.** Each `MainUI-<model>-<mode>` binary in `.tmp_update/bin` becomes a shell wrapper that `exec`s Open MainUI, and the stock binary is kept beside it as a fallback. `runtime.sh` still starts `./MainUI` exactly as before and still picks up `/tmp/cmd_to_run.sh`.
- **The boot sequence was not replaced and nothing in it moved into a compiled program.** `updater` is byte-identical to Upstream. `runtime.sh` is still shell and grew from 971 to 1,889 lines. The one new compiled program in the boot path is `warmup`, 57 lines of C that call `SDL_Init` in the background.
- **There is no Rust** in any branch examined. The toolchain is Upstream's.
- **No C program of Upstream was dropped.** 19 of 34 `src/` directories were changed, 15 are untouched, and 4 were added.
- **Boot-time numbers are few and narrow.** The largest cost named is the first SDL video initialisation after a cold boot, about 2 s, which both stock MainUI and Open MainUI pay. The project states that Upstream itself was never timed on a device.

## 1. Identity and state

| Fact | Value | Source |
|---|---|---|
| Name | RedOnion, "formerly OnionPlus" | `README.md` |
| Tagline | "Like Onion but faster, safer and smarter - with more features and cores!" | `README.md`, repository description |
| GitHub fork parent | `OnionUI/Onion` | `gh api repos/Amiga500/Onion` |
| Repository created | 2026-01-25 | same |
| Last push | 2026-11-30 (UTC) | same |
| Stars / forks / open issues | 161 / 9 / 9 | same, read 2026-11-29 |
| Licence | GPL-3.0 | same |
| Default branch | `release/4.5.0` | same |
| Makefile identity | `TARGET=RedOnion`, `VERSION_BASE=4.5.0` | `Makefile:6,12` |

**Stated goals** (claims, `README.md`): an "independent build" that "isn't here to replace Onion, but to add to it"; it "fixes" bugs, "improves" speed, reliability and battery life, and "adds" features and cores, while keeping "Onion's layout, so your games, saves and themes carry over". `docs/TECHNICAL.md` describes the earlier OnionPlus phase as "an experiment in how far Onion's everyday paths can be optimized".

**Fork point.** `git merge-base` of every branch I checked against `upstream/main` is `07505ea5`, the Base. `docs/TECHNICAL.md` says the same ("`OnionUI/Onion:main` (`07505ea5`)") and adds that Mini Flip support "is a port, not a rebase onto official `v4.5-dev`".

**Divergence from `upstream/main`** (`git rev-list --left-right --count`):

| Branch | Head | Last commit | Behind | Ahead |
|---|---|---|---|---|
| `release/4.5.0` (default) | `89510932` | 2026-11-23 | 0 | 444 |
| `release/4.5.1` | `097ed265` | 2026-11-09 | 0 | 446 |
| `beta/4.5.1` | `06ed5c3a` | 2026-11-26 | 0 | 717 |
| `v5-alpha` | `00f79057` | 2026-11-17 | 0 | 628 |
| `wip/unified-ui` | `1f2fa67d` | 2026-11-24 | 0 | 712 |
| `release/stable-open-mainui` | `7d317331` | 2026-10-09 | 0 | 88 |
| `main` | `048db61a` | 2026-08-27 | 0 | 80 |

The diff of the default branch against the Base is 1,484 files, +273,250 / −2,849 lines (`git diff --shortstat`). Much of that is vendored code and assets: HarfBuzz under `third-party/SDL_ttf-script`, Open MainUI, a theme and console pictures.

**Branches.** 57 on the remote. Besides those above: `release/4.4.0`, `release/4.4.0-ota`, the older lines `OnionPlus`, `Onion+`, `onionplus-compact`, `OnionRefactor`, nine `onionplus/NN-*` review branches, six `copilot/*`, several `feat/*`, `fix/*`, `test/*` and sixteen `wip/*` (among them `wip/new-ui`, `wip/unified-ui`, `wip/ui-review`).

**History shape.** The oldest commit above the Base on the default branch is dated 2026-09-28 and its message says "Squashed history of the OnionPlus review; the tree is identical to onionplus-compact" (`38770634`). Releases exist from 2026-08-24, so earlier history lives on other branches. Commit authors on the default branch: 305 commits by an author named "Claude", 129 by `Amiga500`, 4 by Alessandro Rodi, 3 by `robcodedev`, 3 by two others. Commit messages carry `Co-Authored-By: Claude …` trailers.

**Releases.** 32 returned by the releases API, from `OnionPlus-v4.4.0-beta-20260824-82fab865` to `RedOnion-v4.5.1-b2-20261120-ec94ce86` (prerelease). Newest non-prerelease: `RedOnion-v4.5.0-20261106-3d9f2add`. Tags also exist for `RedOnion-v4.5.1-b3-20261121` and `-b4-20261122` with no release listed. The 4.5.0 zip had 897 downloads when read. Releases are built by GitHub Actions (`.github/workflows/pre-release.yml`, `tagged-release.yml`).

**Devices.** It claims Miyoo Mini, Mini v4, Miyoo Mini Plus and Miyoo Mini Flip (`README.md`). The source shows three model ids in `runtime.sh:10-12` (283, 285, 354) and adds `MainUI-285-clean` and `MainUI-285-expert`, which the Base does not have. `docs/TECHNICAL.md` says on-device measurements "come from one Mini+ so far".

## 2. Interface

### It replaces MainUI with Open MainUI, behind a wrapper

- **The launcher is third-party.** `third-party/open-mainui/README.md`: "An open-source replacement for MainUI … Written in C11 against SDL 1.2, the same libraries Onion already ships." Its origin is `https://github.com/robcodedev/onionos-mainui-opensource` (created 2026-09-26, GPL-3.0, C; `gh api`). RedOnion's README credits `@robcodedev` for it.
- **It is vendored as a subtree.** First import `cb2b5374` (2026-10-04, "Merge commit '15cfd5dd…' as 'third-party/open-mainui'"), then one merge per version: 1.0.4 through 1.0.10 and 1.1.0 (`7d9f99fb`, 2026-11-06). 13 commits touch the directory. One local patch was made and later dropped (`0d4aa89e`, `8a96f092`).
- **How it is installed** (`src/openMainUI/install.sh`, `src/openMainUI/openMainUI.mk`, `src/openMainUI/MainUI-wrapper.sh.in`): at build time every `.tmp_update/bin/MainUI-*-clean` and `-expert` is moved to `.tmp_update/mainui-test/stock/<variant>`, and a generated shell wrapper takes its place. The Open MainUI binary goes to `.tmp_update/mainui-test/MainUI`. `OPEN_MAINUI ?= 1` makes this the default for `dist`.
- **The wrapper** runs `exec "$open" --sd-root /mnt/SDCARD --device real --handoff-dir /tmp`. It falls back to the stock binary when `.tmp_update/mainui-test/DISABLED` exists or the Open MainUI binary is missing. Its comment: "exec keeps the process named MainUI for keymon."
- **`runtime.sh` is unaware of the swap.** `mount_main_ui` (`runtime.sh:1322`) still bind-mounts `bin/MainUI-$DEVICE_ID-$mode` onto the MainUI path and `launch_main_ui` (`runtime.sh:328`) still runs `./MainUI` from `miyoo/app` with `LD_PRELOAD=libpadsp.so`.
- **Stock MainUI is still shipped.** The six stock binaries are in the tree (four from the Base, two added for model 285).

### Open MainUI's code

| Aspect | What the source shows | Where |
|---|---|---|
| Language | C11, `-std=c11 -Wall -Wextra -Wshadow -Wredundant-decls -Werror` on the host | `third-party/open-mainui/Makefile` |
| Size | 65 `.c` files, 30,027 lines; 33,605 with headers | `find src`, `wc -l` |
| Layout | `app/`, `core/`, `catalog/`, `menus/`, `ui/`, `platform/`, `localization/` | `third-party/open-mainui/src/README.md` |
| Libraries linked | SDL 1.2, SDL_image, SDL_ttf, SQLite (Onion's `lib/libsqlite3.so`), `libshmvar`, pthread, libm, libdl | `Makefile`, device section |
| Vendored | cJSON 1.7.19 only | `vendor/README.md`, `THIRD_PARTY_NOTICES.md` |
| Loaded at run time | Onion's FFmpeg 2.4 libraries by `dlopen()` for video; `MI_DISP_GetLcdParam`/`SetLcdParam` by `SDL_LoadFunction` | `src/platform/video.c:184`, `src/app/settings_page.c:302` |
| Device flags | `-O2 -marm -mtune=cortex-a7 -march=armv7ve -mfpu=neon-vfpv4 -mfloat-abi=hard`, `--gc-sections`, stripped | `Makefile`, `ONION_*` |
| Tests | 110 files under `tests/`: C unit suites plus Python-driven fixtures | `Makefile`, `tests/` |

**Drawing.** `SDL_SetVideoMode(640, 480, 32, SDL_HWSURFACE)` on the device (`src/app/startup.c:295-296`). All drawing goes to a separate 640×480 software surface (`startup.c:303-307`), which is then copied rotated to the display and presented with `SDL_UpdateRects` or `SDL_Flip` (`src/app/render.c:786-796`). It touches `/dev/fb0` directly only to reset the pan offset around SDL start and stop (`startup.c:44`), to probe geometry for logs (`src/platform/framebuffer_probe.c`), and for an experimental `FBIO_WAITFORVSYNC` wait in the carousel (`render.c:659-690`). Its README says "MainUI runs at 640x480 on every model".

**Input.** SDL key events, remapped by a table copied from Onion's `src/common/system/keymap_sw.h` (`src/platform/input.c`). It additionally opens `/dev/input/event0` to read Menu button releases (`startup.c:803`, `src/platform/menu_button.c`). Idle waiting is `SDL_WaitEvent` or a 10 ms poll (`src/app/loop.c:530-690`).

**Processes.** The source shows `popen("dmesg")` and `popen("/etc/fw_printenv miyoo_version")` in the About screen (`settings_page.c:173,261`), and `fork`/`execve` in `src/app/pdf.c` and `src/platform/device_adapter.c`. `src/README.md` claims "These modules do not execute SD scripts."

### MainUI contracts it keeps

| Contract | Kept? | Evidence |
|---|---|---|
| `/tmp/cmd_to_run.sh` | Yes. Written to `<handoff-dir>/cmd_to_run.sh`, and `runtime.sh` still does `mv -f /tmp/cmd_to_run.sh $sysdir/cmd_to_run.sh` | `src/platform/launch.c:186`, `runtime.sh:412` |
| `config.json` per package, with its `launch` key defaulting to `launch.sh` | Yes | `src/catalog/catalog.c:345,372` |
| `launch.sh` and the `launch.sh:<rom>` record form | Yes | `src/platform/launch.c:66`, `src/catalog/library.c:49` |
| `system.json` | Read and written; "As stock at every start: keymon's live settings from system.json" | `src/app/startup.c:150,820-827`, `src/platform/system_config.c` |
| Themes and a theme's `config.json` | Read; README claims stock themes "work unchanged" | `src/ui/theme.c:525-632`, `docs/THEMES.md` |
| ROM caches `<name>_cache6.db` (SQLite) | Read, built and repaired; WAL caches refused | `src/catalog/catalog.c:963-1460`, `src/catalog/cache.c`, `docs/CATALOG_CACHE.md` |
| `miyoogamelist.xml` | Read | `src/catalog/gamelist.c:843` |
| `Roms/recentlist.json`, `recentlist-hidden.json`, `favourite.json` | Read and written | `src/catalog/library.c:435-508`, `saved_actions.c` |
| `/appconfigs/romwinidx.json` | Yes | `src/app/positions.c:14` |
| `/tmp/state.json` | Written at launch | `src/platform/launch.c:187` |
| `/tmp/.offOrder` for shutdown | Written as an empty file | `src/platform/device_request.c:16-19` |
| `/tmp/stay_awake` | Used while a PDF is open | `src/app/pdf.c:79` |
| Language files | Loaded on demand from the SD card | `src/localization/language.c` |
| keymon's behaviour (SIGKILL of MainUI, injected keys, Y flag) | Handled explicitly in many comments | `src/app/screen_events.c:1449-2132`, `src/app/session.c:517` |

**New files it adds beside the contracts**, all in the handoff directory (`/tmp`): `mainui-handoff` (lock), `mainui-return.json`, `mainui-favourite-folder-return`, `mainui-context-search-postgame` (`src/platform/launch.c:186-234,396`), `mainui-wifi-request.sh` (`device_request.c:78`), `mainui-exit` (timing, `src/app/main.c:23`) and `console-position.json` (`runtime.sh:17-23`). Config it reads under `.tmp_update/config`: `console-view.json`, `.romListVideoPreview`, `.romListTitleScroll` (`CHANGELOG.md`, `docs/RESOURCE_LIMITS.md`).

**Launch command checks.** Open MainUI refuses launch paths that contain quotes, backticks, backslashes or colons, citing how `runtime.sh` parses the command (`src/platform/launch.c:17-36`).

**RedOnion's own work around it.** `runtime.sh` gained `restore_console_position`/`save_console_position`; Tweaks gained a "Game list" menu that writes the files Open MainUI's `src/core/config.c` reads, guarded by a checksum check in the build (`src/openMainUI/openMainUI.mk:50-65`, `config.sha256`); `game_list_options.sh` grew by 283 lines.

### Other UI work

Branches `wip/new-ui`, `wip/unified-ui` and `wip/ui-review` exist. In `wip/new-ui` (`001f3c7d`) the only added `src/` directory beyond `beta/4.5.1` is `src/progressUI`. I did not read these branches' code.

## 3. Boot

### `updater`

Byte-identical to the Base (`git diff --quiet upstream/main HEAD -- static/build/.tmp_update/updater`), also on `beta/4.5.1`, `v5-alpha`, `wip/unified-ui`, `wip/new-ui` and `feat/open-mainui`. It is still the 8-line script that runs `./runtime.sh` and reboots.

### `runtime.sh`

Still POSIX shell. 971 lines at the Base, 1,889 on the default branch, 2,151 on `beta/4.5.1`. 19 commits touch it on the default branch. Function count went from 37 to 66. What the source shows changed:

| Change | Where | Commit |
|---|---|---|
| Timing marks from `/proc/uptime`, active only with logging on, written to `logs/timing.log` | `perf_now`, `perf_begin`, `perf_end`, `runtime.sh:32-66` | `38770634`; TECHNICAL.md names `1592866e` |
| Device model detection: Hall sensor first for the Miyoo Mini Flip, then AXP | `detect_device_model`, `runtime.sh:68-85` | `38770634` |
| `swapon` of the 128 MB swap file moved to the background | `create_swap`, `runtime.sh:1511` | TECHNICAL.md names `29791efc` |
| Background `warmup` (see below) | `start_warmup`, `runtime.sh:1588`; called in `init_system` | `582d3b26`, `b019b779` |
| Framebuffer layout set once before the boot screen through `fbmode`, and skipped before MainUI when already correct | `init_system`, `commit_mainui_fbmode`, `launch_main_ui:347-372` | `38770634`, `c0ecd97f` |
| Audio server readiness polled every 50 ms instead of a fixed `sleep 0.5` | `runifnecessary`, `runtime.sh:1745` | TECHNICAL.md names `29791efc` |
| `system.json` replaced by temp file, flush and rename | `replace_file_safely`, `load_settings`, `runtime.sh:1604-1666` | `38770634` |
| Network check queued in the background when one is already running | `check_networking`, `run_network_check`, `queue_network_check`, `runtime.sh:1809-1852` | `38770634` |
| Dirty-SD-card notice from `dmesg` | `sd_card_dirty`, `check_sd_card`, `runtime.sh:1854-1872` | `d013fba3` |
| Launch command parsed with shell parameter expansion instead of `grep`/`awk` pipelines | `launch_game`, `read_file_to`, `cmd_with_rom_path` | TECHNICAL.md names `85bc9f21` |

Not everything the docs describe is in this tree as described. `docs/TECHNICAL.md` says Wi-Fi comes up "in the background" after the menu; on the default branch `start_networking` (`runtime.sh:1765`) still calls `check_networking` in the foreground, which runs `update_networking.sh check`. Whether that script backgrounds its own work I did not trace (it grew by 331 lines).

### Main loop

The same four-state loop as the Base (`runtime.sh:260-265`): `check_main_ui`, `check_game_menu`, `check_game`, `check_switcher`. The source shows `state_change` (`runtime.sh:268`) no longer runs `pgrep keymon`, `touch` and a global `sync` on every state change: it reads `/proc/$keymon_pid/comm` and uses a shell builtin for the flag file. An explicit `sync` follows MainUI's exit (`runtime.sh:399`) and others remain elsewhere in the script. `freemma` is still run after MainUI (`runtime.sh:410`).

### Shutdown

`bin/shutdown` is identical to the Base on the default branch. On `beta/4.5.1` it differs (+53 / −10; head commit subject "Shutdown: note what still holds the card when it cannot be unmounted", `8401a7bb`); I did not read that version. `src/keymon/keymon.c` changed by +582 lines on the default branch, covering Miyoo Mini Flip lid suspend and other paths; I did not isolate its shutdown changes. The 4.5.0 release notes claim the installer "now restarts through RedOnion's clean shutdown" while "the OTA update still restarts with a plain reboot".

### What moved out of shell into a compiled program

| Program | Size | Role in boot | Origin |
|---|---|---|---|
| `src/warmup` | 57 lines of C | Calls `SDL_Init(SDL_INIT_VIDEO)`, logs the time, exits without `SDL_Quit` | `robcodedev`, `b019b779` (2026-10-18) |
| `src/fbmode` | 442 lines of C | Replaces `fbset` for resolution changes on 752×560 panels: preclear, set mode, poll until geometry matches, clear pages | `0305862b` (2026-09-28); TECHNICAL.md says ported from `OnionUI/Onion:v4.5-dev` |

Neither replaces `runtime.sh` logic of Onion's own; `warmup` is a new step and `fbmode` replaces a system tool. No sequencing, state loop, launch parsing or settings handling moved into a compiled program. Separately, some shell-outs inside C programs were removed: TECHNICAL.md claims `system()` calls in C fell from 73 to 46 and that the blue-light schedule is now checked in-process in keymon.

### Boot-time numbers

| Number | Kind | Source |
|---|---|---|
| First `SDL_Init(SDL_INIT_VIDEO)` after a cold boot costs "about 2 s"; `warmup` makes it "about 1 s faster to MainUI", "Tested on a device by robcodedev and Amiga500" | claim | commit `582d3b26`; comment at `runtime.sh:1569-1573` ("Realistic gain is about 1 second") |
| `sdl-init` 2201 ms on the first start after power on, 142 and 125 ms on return from a game; theme load 233 / 168 / 144 ms. Miyoo Mini Plus, Open MainUI 1.0.4 | measured by Amiga500, from `MainUI.log` | [issue #240](https://github.com/Amiga500/Onion/issues/240) |
| Wrapper `exec` to first framebuffer change: Open MainUI 1.0.4 3.17 s vs stock 3.57 s after power on; 0.63 s vs 0.94 s on return from a game. Same Miyoo Mini Plus and card | measured by Amiga500 with a probe | [issue #240](https://github.com/Amiga500/Onion/issues/240) |
| Pre-reading SDL libraries and `config.json` files at boot "made no difference" (`sdl-init` 2235 ms) | measured by Amiga500 | [issue #240](https://github.com/Amiga500/Onion/issues/240) |
| "MI_SYS_Init inside SDL costs about 230 ms warm and 1231 ms cold, so it dominates startup" | claim | `third-party/open-mainui/docs/RESOURCE_LIMITS.md` |
| Around a game on a Miyoo Mini Plus: `game_prepare` 0.15–0.20 s, `game_exit` 0.09–0.27 s, `mainui_prepare` 0.04–0.20 s, `mainui_return` 0.06–0.10 s | measured with the timing log | `docs/TECHNICAL.md`, "Measured on a Miyoo Mini+" |
| Wi-Fi and services "come up about three seconds after the menu is on screen" | measured, one device | `docs/TECHNICAL.md` |

No total power-on-to-menu time is published anywhere I read, for RedOnion or for Upstream. `docs/TECHNICAL.md` says so itself: on-device figures "compare OnionPlus builds on the same Miyoo Mini+; OnionUI itself has not been timed on the device", and its commit timeline records "device timings taken out of the highlights and boot-time comparisons dropped" (`69cd4b91`). The `boot`, `boot_init`, `boot_network`, `boot_swap`, `boot_audio`, `boot_display` and `warmup` marks exist in `runtime.sh`, but I found no published values for them.

## 4. Rust and toolchain

- **No Rust.** No `Cargo.toml` and no `.rs` file in `release/4.5.0`, `beta/4.5.1`, `v5-alpha`, `wip/unified-ui`, `wip/new-ui` or `feat/open-mainui` (`git ls-tree -r`). GitHub's language breakdown lists C, Shell, C++, MDX, Makefile and others, and no Rust. The only tree matches for "rust" are a Samba library name and `rustation_libretro.info`.
- **Toolchain is Upstream's**: Docker image `aemiii91/miyoomini-toolchain:latest` (`Makefile:62`, `.github/workflows/build.yml`), GNU make, `arm-linux-gnueabihf-gcc`.
- **Build changes it claims** (`docs/TECHNICAL.md` §9): `-O2 -ffunction-sections -fdata-sections -Wl,--gc-sections`, a parallel-safe `make`, a host-only `make unit-test`.
- **CI** (`.github/workflows/test.yml`): host unit tests with an ASan/UBSan subset, a NEON job under `qemu-user-static`, and a legacy GTest job set to `continue-on-error`.
- **Open MainUI builds separately** with its own Makefile, called from Onion's with a cleaned environment (`src/openMainUI/openMainUI.mk:36-38`). A prebuilt binary can be installed instead when `third-party/open-mainui-prebuilt/MainUI` exists (`openMainUI.mk:12-29`); that directory is not in the default branch tree.

## 5. The rest of Onion's C programs

Counted with `git diff --name-only upstream/main HEAD -- src` on the default branch: 162 files, +33,818 / −2,234.

| Status | Directories under `src/` |
|---|---|
| **Dropped** | none |
| **Untouched** (15) | axp, bootScreen, clock, detectKey, easter, gameNameList, libgamename, pippi, pressMenu2Kill, read_uuid, renameRom, sendUDP, sendkeys, setState, tree |
| **Changed** (19), files changed | common 56, gameSwitcher 21, tweaks 14, installUI 11, packageManager 9, keymon 6, playActivity 6, themeSwitcher 6, infoPanel 4, batmon 3, playActivityUI 3, batteryMonitorUI 2, jpg2png 2, chargingState 1, cpuclock 1, mainUiBatPerc 1, pngScale 1, prompt 1, randomGamePicker 1 |
| **Added** (4) | fbmode (C), warmup (C), pngresize (C with stb headers, by `robcodedev`, `fd71063c`), openMainUI (shell and make glue, no C) |

`beta/4.5.1` adds seven more: audiotune, buttonlab, displaycal, kidsMode, pdflight, restore_lcd_csc, sdcarddoctor. None is removed there either.

All remain C. Changes the docs describe in `src/common` and the apps (claims, `docs/TECHNICAL.md` §1–6): nine NEON pixel routines, cached text surfaces, atomic writes of settings and JSON, idle sleeping in SDL UI loops, bounded string calls, NULL guards. `test/` holds 101 files in this tree against 7 at the Base.

## 6. Performance, memory and problems stated

**Performance claims** (`docs/TECHNICAL.md`, "At a glance"; each is marked there as counted from source, host-measured or device-measured):

- Processes to parse a game launch: "~25" to "~2".
- SD-card writes per volume step: "~14" to "1". Flushes per return to the menu: 2 to 1.
- SDL menus (GameSwitcher, Tweaks and others) no longer spin a core while idle.
- Play Activity with 60,000 sessions: 66 ms to 34 ms, on an x86 host.
- "Not claimed here: frame rates or battery life."

**Memory claims:**

- Open MainUI is "around 400 KB against the original's 1.4 MB" because it links Onion's SQLite instead of a static copy (`third-party/open-mainui/README.md`). `vendor/README.md` and `CHANGELOG.md` say "around 200 KB". The stock binaries added for model 285 are 1,443,156 bytes each (`git diff --stat`). I did not build Open MainUI, so its size is unverified.
- Open MainUI sets explicit budgets: 32 MiB for theme artwork, 24 MiB for menu icons, a 32-image thumbnail cache of about 11 MiB, 65,536 entries per ROM folder (`docs/RESOURCE_LIMITS.md`). No measured resident memory figure is published; the timing report prints `peak-rss` to the log (`docs/TIMING.md`).
- RedOnion claims it fixed a leak of "~570 KB + 1 descriptor" per MainUI-cache lookup in Onion's shared code, host-measured on a 5,000-game cache (`docs/TECHNICAL.md`, "Memory that stays free").
- Open MainUI's audio buffer choice: 128 frames "raised MainUI's idle CPU use from 0.9 to 1.6 % in testing" (`CHANGELOG.md`).

**Problems encountered:**

- **Cold-start SDL cost** of about 2 s, traced to the first graphics initialisation after boot, not to SD reads ([issue #240](https://github.com/Amiga500/Onion/issues/240)). `warmup` is the response.
- **On-demand loading shows "Loading" panels** on first entry to a console or Apps after power on; stock loads everything at start. The reporter's case was attributed to the SD card and closed ([issue #240](https://github.com/Amiga500/Onion/issues/240)).
- **Early Open MainUI regressions** against the patched stock MainUI: ROM folders refreshed on every power on, folders failing to open, missing Tweaks options ([issue #238](https://github.com/Amiga500/Onion/issues/238), closed).
- **Resolution switching on 752×560 panels** ("dizzy lines" from stale pixels at the old row pitch) is why `fbmode` exists (`src/fbmode/fbmode.c:1-40`). Open MainUI's README says switching "relies on Onion 4.5-dev fixes that are submitted but not merged yet".
- **`freemma`** took 2.1 s once after Wi-Fi was turned on from MainUI; "Same in Onion" (`docs/TECHNICAL.md`, "Known issues").
- **Reverted optimisations**: a slower OSD bar thread flickered in games and a slower low-battery thread hid the icon; both went back to Onion's values (`bad01676`, `4b29af90`, per `docs/TECHNICAL.md` §4).
- **Translations**: some Open MainUI labels stay in English, and Arabic and Bengali need a font and shaping library it does not include (`third-party/open-mainui/README.md`).
- **Open issues at the time of reading** (9): among them [#354](https://github.com/Amiga500/Onion/issues/354) "When pressing the Menu button it also presses L button", [#352](https://github.com/Amiga500/Onion/issues/352) "can't scroll through titles on picture screens", [#350](https://github.com/Amiga500/Onion/issues/350) "Mini Flip- Video Player continues with lid closed", [#340](https://github.com/Amiga500/Onion/issues/340) "Activity tracker counting incorrectly".
- **Disclosure** in Open MainUI's README: "most of this source code was created with help of AI. Some code has been reviewed by humans, but far from everything."

**Inconsistencies inside the project's own documents:** the test count is "more than 1,600" in `README.md`, 1,507 in the header of `docs/TECHNICAL.md` and 1,471 in its totals table; Open MainUI's size is 400 KB in one file and 200 KB in two others; the wrapper and install script still call themselves "test branch only" while shipping on the default branch.

## Could not establish

- **Total boot time**, power on to first menu, for RedOnion or for Upstream on any device. None is published; the timing marks exist but their values are not in the repository.
- **Whether Open MainUI is faster than stock MainUI overall.** The only side-by-side figures are the two rows in issue #240, taken by the project owner on one device with Open MainUI 1.0.4.
- **Open MainUI's real binary size and memory use.** Not built, not run.
- **Whether themes and every MainUI contract behave identically.** The table in section 2 shows which files the code reads and writes, not that behaviour matches stock.
- **Shutdown changes.** Not isolated in keymon; the `beta/4.5.1` version of `bin/shutdown` was not read.
- **Whether Wi-Fi bring-up at boot is in the background on the default branch**, as the docs say. `update_networking.sh` was not traced.
- **The content of the `wip/new-ui` and `wip/unified-ui` branches** beyond their `src/` directory lists.
- **Open MainUI's own upstream history.** Only RedOnion's subtree copy was read, not `robcodedev/onionos-mainui-opensource` itself.
- **Commit SHAs that `docs/TECHNICAL.md` cites** (`fee6c4b`, `29791efc`, `1592866e`, `85bc9f21` and others) were not checked against the squashed default branch; where the table in section 3 names them, it says so.
