# Inventory of Onion's shell scripts

Research for [#8](https://github.com/urquiaernesto/Onion/issues/8), part of the map [#4](https://github.com/urquiaernesto/Onion/issues/4). It records facts for the later decision on which shell scripts get ported ([#11](https://github.com/urquiaernesto/Onion/issues/11)). It makes no recommendation.

- **Date**: 2026-11-29
- **Baseline**: `upstream/main` at `07505ea5` (release 4.4.0-beta-20260120). The Fork's `main` has the same shell files.
- **Sources**: the repository itself. Every caller cited below is a `file:line` in this tree, a string found in a shipped binary, or the Upstream git history. Nothing comes from secondary write-ups.

## Answer in short

The repository holds **286 shell files with 15,726 lines**: 271 files ending in `.sh` (15,474 lines) and 15 shell files with another extension or none (252 lines).

| Class | Files | Lines | Code lines |
|---|---|---|---|
| own logic | 44 | 11030 | 8149 |
| thin glue | 55 | 740 | 483 |
| MainUI contract | 152 | 1501 | 1051 |
| installer | 27 | 1239 | 898 |
| build tooling | 7 | 310 | 217 |
| vendored | 1 | 906 | 677 |
| **Total** | 286 | 15726 | 11475 |

Code lines exclude blank lines and comment lines.

- **Own logic is concentrated**: 44 files hold 11,030 lines, and the 12 largest of them hold 7,196. `runtime.sh` alone is 971 lines.
- **MainUI contract is wide and shallow**: 151 `launch.sh` files, one per package, named by 151 `config.json` files, plus `bin/mainui_off_order`. 112 of the 129 emulator launchers are the same 7 lines but for a core name.
- **Upstream changes few scripts often**: five files stand far above the rest (`runtime.sh` 125 commits, `install.sh` 37, `game_list_options.sh` 23, `update_networking.sh` 18, `ota_update.sh` 17). 23 of the 44 own-logic scripts have not changed since 2024-01-01.
- **Upstream shell activity has slowed**: commits touching any `.sh` file were 227 in 2023, 47 in 2024, 7 in 2025 and 10 in 2026 (all in January).

## Method

1. Listed files with `git ls-files`, kept `*.sh`, and added every other tracked file that starts with `#!` and is shell. Two Python 2.7 library helpers under `lib/parasyte` also start with `#!/bin/sh`; they belong to the bundled Python and are left out.
2. Measured size with a line count and a count of non-blank, non-comment lines.
3. Found callers with `git grep` for each script name across `src/`, `static/`, `Makefile`, `.github/` and `third-party/`, then `strings` on the shipped binaries for scripts with no caller in source.
4. Read each script to record its role, the tools it runs and the Onion programs it calls. Tool lists name what is worth knowing; ubiquitous busybox applets (`cat`, `grep`, `rm`, `echo`) are omitted.
5. Measured Upstream history with `git log upstream/main -- <path>`. "Upstream commits" is that path-limited count. Where `--follow` finds more because the file was renamed, the larger number is given as "with renames". "Since 2024" counts commits from 2024-01-01.

### Classes

| Class | Meaning |
|---|---|
| own logic | Holds decisions, parsing or state of Onion's own. It would be code in a program. |
| thin glue | Sets an environment and runs one thing, or forwards a call. No decisions worth the name. |
| MainUI contract | MainUI runs it by a name MainUI dictates: `launch.sh` through `config.json`, or a name compiled into the MainUI binary. |
| installer | Runs while installing or updating, before Onion's runtime starts. |
| build tooling | Runs on the build host or a developer's machine and never on the device. Added by me: none of the four requested classes fits these 7 files. |
| vendored | Third-party shell copied into the tree. Added by me for one file, `shellect.sh`. |

**"(J)" marks a classification that is my judgment**, usually a small script that sits between own logic and thin glue. Unmarked classes follow directly from what the script does and who calls it. 19 files carry the mark.

## How shell is wired into Onion

- **Boot chain**: stock firmware starts `/mnt/SDCARD/.tmp_update/updater` (that hook lives in the firmware, outside this repo), which runs `runtime.sh` and reboots if it exits. `runtime.sh` never returns: it loops MainUI, game list options, game, GameSwitcher.
- **MainUI to shell**: MainUI writes the command for the chosen entry to `/tmp/cmd_to_run.sh` (string in the binary) and exits. `runtime.sh` moves that file to `.tmp_update/cmd_to_run.sh`, inspects and rewrites it, then executes it. The command names the package's `launch.sh`.
- **`launch.sh` is also read as data**: `runtime.sh:361` greps the launch script for `.retroarch/cores` to decide whether a core override applies, `runtime.sh:506-510` edits it in place with `sed -i` to inject `--appendconfig`, and `game_list_options.sh:374` parses it to find the default core.
- **C to shell**: 13 scripts are run from C in `src/` by absolute path (`blue_light.sh`, `screen_recorder.sh`, `cue_gen.sh`, `m3u_gen.sh`, `miyoogamelist_gen.sh`, `app_sorter.sh`, `update_networking.sh`, `wpsclient.sh`, `pacman_install.sh`, both `themes_extract_*.sh`, and the two diagnostics scripts Tweaks discovers by scanning their directory). `bin/shutdown` is run by name through `PATH`. Package `install.sh` and `uninstall.sh` hooks are run by packageManager.
- **Shell inside C**: besides whole scripts, C code holds inline shell. A rough pattern count of `system()`, `popen()` and `exec*()` call sites gives about 36 in tweaks, 21 in keymon, 15 in `src/common`, 6 in gameSwitcher, 5 in gameNameList, 3 in themeSwitcher and 2 in packageManager. The count is approximate.
- **Non-Onion callers**: the MainUI binaries name `mainui_off_order`; the prebuilt `disp_init` binary names `disp_csc_reset.sh`; Onion's patched RetroArch calls `change_resolution.sh`.
- **Shell to C**: by a word match on program names, 26 of Onion's 32 programs are run from at least one shell file. infoPanel is the most used (22 files), then prompt, pressMenu2Kill and pngScale. The six that no shell file runs are easter, gameNameList, pippi, sendkeys, sendUDP and tree.
- **State passes through flag files**: `/tmp/.offOrder`, `/tmp/quick_switch`, `/tmp/network_changed`, `/tmp/state_changed`, `/tmp/new_res_available`, `.tmp_update/config/.*` and others are written and read by both C and shell.
- **Three scripts live in `src/`** and reach the device because `Makefile:91` copies every `src/**/script` directory into `.tmp_update/script`.

## Inventory by script

Paths are relative to `static/build/.tmp_update/` unless they start with `static/`, `src/` or `.github/`. "Lines / code" is total lines and code lines.

### Boot, main loop and shutdown

| Script | Lines / code | Class | Runs on | Role | Called by | External tools | Onion programs | Upstream commits | Since 2024 | Last change |
|---|---|---|---|---|---|---|---|---|---|---|
| `updater` | 8 / 5 | thin glue | Onion | Entry point: `cd` to `.tmp_update`, run `runtime.sh`, reboot if it ever exits. | Stock firmware at boot (the hook is outside this repo; inferred from `keymon.c:104-124` naming the `updater` process and from the installer placing it) | `reboot` | none | 5 | 0 | 2023-07-08 |
| `runtime.sh` | 971 / 705 | own logic | Onion | Boot sequence and the main loop: MainUI, game list options, game or app launch, GameSwitcher, shutdown. Detects the model, loads and saves `system.json` per device, restores the clock, picks the MainUI binary, rewrites the launch command (core override, `--appendconfig`), switches to 752x560. | `updater` | `/customer/app/jsonval` and `audioserver` (stock), `fbset`, `mount`, `awk`, `sed`, `dd`/`mkswap`/`swapon`, `ip`, `pgrep`/`killall`, `filebrowser`, `freemma`, RetroArch | axp, read_uuid, batmon, keymon, themeSwitcher, chargingState, bootScreen, detectKey, mainUiBatPerc, playActivity, infoPanel, gameSwitcher, setState | 125 | 27 | 2026-01-20 |
| `bin/shutdown` | 85 / 64 | own logic (J) | Onion | Clean power-off: copies itself to `/tmp`, kills everything holding the SD card, saves `system.json` per device, unmounts the bind mounts and the card, then reboots or powers off depending on the model. Shadows the system `shutdown` through `PATH`. | `runtime.sh` (`check_off_order`), `keymon.c:192`, `chargingState.c:255` | `fuser`, `umount`, `swapoff`, `su`, `nohup`, `/sbin/poweroff` | read_uuid | 6 | 0 | 2023-10-18 |
| `bin/mainui_off_order` | 3 / 3 | MainUI contract | Onion | Power-off hook: touches `/tmp/.offOrder` and kills MainUI so `runtime.sh` runs the shutdown path. | MainUI: the name is a string inside all four `MainUI-*` binaries | `pkill` | none | 1 | 0 | 2023-06-29 |
| `script/log.sh` | 5 / 6 | thin glue | Onion | `log()` helper, sourced. Writes to `logs/<name>.log` only when `config/.logging` exists. | Sourced by 14 scripts | `tee`, `date` | none | 1 | 0 | 2023-07-22 |
| `script/init_env.sh` | 4 / 3 | thin glue | Onion | Exports `PATH` and `LD_LIBRARY_PATH` for an interactive shell. | The person at the device over SSH (`website/docs/07-apps/03-network-features/03-ssh-sftp.md:74`) | none of note | none | 1 | 0 | 2023-04-05 |
| `script/lcdvolt.sh` | 14 / 10 | thin glue | Onion | Lowers the LCD voltage on the Miyoo Mini Plus when `config/.lcdvolt` is set. | `runtime.sh:786` | none of note | axp | 1 | 0 | 2023-04-10 |
| `script/change_resolution.sh` | 23 / 16 | thin glue | Onion | Sets the framebuffer size and signals batmon and keymon. Duplicates `change_resolution()` in `runtime.sh`. | Onion's patched RetroArch (`third-party/RetroArch-patch/src/gfx/drivers/miyoomini/sdl_miyoomini_gfx.c:795`) | `fbset`, `killall` | batmon, keymon (signals) | 2 | 2 | 2024-02-24 |
| `script/disp_csc_reset.sh` | 64 / 37 | own logic (J) | Onion | Reads display settings from `system.json`, converts them to what `mi_disp` expects and writes them to `/proc/mi_modules`. | The prebuilt `disp_init` binary (string in the binary) | `jq` | none | 1 | 1 | 2024-02-18 |
| `script/patch_ra_cfg.sh` | 40 / 30 | own logic (J) | Onion | Merges a `key = "value"` patch file into `retroarch.cfg` or another config. | `runtime.sh:453` on every game launch, migrations 2, 6, 12, 14, `Netplay.sh:46` | `sed`, `grep` | none | 1 (2 with renames) | 0 | 2023-04-08 |
| `script/remove_last_recent_entry.sh` | 15 / 11 | thin glue | Onion | Drops the first line of the recents list. | `runtime.sh:393`, PICO-8 `launch.sh:86` | `sed` | none | 2 | 2 | 2024-01-07 |
| `script/stop_audioserver.sh` | 92 / 76 | own logic (J) | Onion | Kills audioserver and the processes preloaded with `libpadsp.so`, then restores volume through `/proc/mi_modules/mi_ao`. | Sourced by 9 package scripts (DraStic, ScummVM, GMU, OpenBOR, both PICO-8, the three Ports back-ends); run by `ota_update.sh:177` | `pgrep`, `awk`, `ps` | none | 4 | 0 | 2023-12-17 |
| `script/dot-clean.sh` | 9 / 5 | thin glue | Onion | Deletes macOS dotfiles and rom cache databases from the SD card. | No caller found in the tree | `find` | none | 3 | 0 | 2023-04-04 |
| `script/redirect/wpa_supplicant` | 7 / 5 | thin glue (J) | Onion | Wrapper that powers Wi-Fi on before starting `wpa_supplicant`. | No caller found; its directory is on no `PATH` in the tree (probably dead) | `axp_test` (stock), `ifconfig`, `udhcpc` | none | 1 | 0 | 2023-04-08 |
| `bin/adv/run_advmenu.sh` | 18 / 11 | thin glue | Onion | Runs the AdvanceMENU frontend and flags a relaunch after a quick switch. | `runtime.sh:191`, AdvanceMENU `launch.sh`, two romscripts | `advmenu` (prebuilt) | none | 2 | 0 | 2023-03-28 |
| `bin/adv/advexec.sh` | 15 / 11 | thin glue | Onion | Bridge from AdvanceMENU back to Onion: writes `cmd_to_run.sh` for the chosen game and quits advmenu. | `advcommand.sh` (itself run by advmenu) | `pkill` | infoPanel | 2 | 0 | 2023-11-03 |

### Game list options (GLO) and its romscripts

| Script | Lines / code | Class | Runs on | Role | Called by | External tools | Onion programs | Upstream commits | Since 2024 | Last change |
|---|---|---|---|---|---|---|---|---|---|---|
| `script/game_list_options.sh` | 627 / 472 | own logic | Onion | The game list options menu (GLO): reads what MainUI was about to launch, builds the menu (reset game, change core, rename, filter, refresh, manual, romscripts), runs the choice. | `runtime.sh:262` | `7z`, `unzip`, `awk`, `sed`, `kbinput` and `filter` (third-party SearchFilter) | prompt, infoPanel, renameRom | 23 (26 with renames) | 4 | 2026-01-20 |
| `script/build_ext_cache.sh` | 27 / 19 | own logic (J) | Onion and build host | Builds `core_extensions.cache` from the RetroArch `.info` files. | `Makefile:186`, `game_list_options.sh:544` | `awk`, `sort` | none | 1 | 0 | 2023-07-08 |
| `script/reset_list.sh` | 16 / 12 | own logic (J) | Onion | Resets the MainUI list position in `/tmp/state.json` and `/appconfigs/romwinidx.json` and deletes the rom cache database. | `game_list_options.sh:591`, package import scripts | `sed`, `awk`, `tac` | none | 2 | 0 | 2023-04-03 |
| `script/transfer_mgba_save.sh` | 83 / 67 | own logic | Onion | Copies an mGBA save over the gpSP one, checking whether the target save is empty. | `game_list_options.sh:612`, migration 20 | `od` | prompt | 1 | 1 | 2026-01-20 |
| `static/build/App/romscripts/Netplay.sh` | 138 / 114 | own logic | Onion | GLO entry "Netplay": computes its own label from `netplay_cores.conf`, asks host or join and which type, dispatches to the netplay scripts. | `game_list_options.sh` (`add_script_files`, line 286) | `awk`, `grep` | prompt | 4 (5 with renames) | 2 | 2026-01-20 |
| `static/build/App/romscripts/Scraper.sh` | 24 / 14 | thin glue | Onion | GLO entry "Scraper": opens `scraper/menu.sh` in the `st` terminal and starts the background scrape. | `game_list_options.sh` | `st` (third-party Terminal) | pressMenu2Kill | 2 (4 with renames) | 1 | 2026-01-20 |
| `static/build/App/romscripts/favorites/favfix.sh` | 5 / 3 | thin glue | Onion | GLO entry: `tools favfix`. | `game_list_options.sh` | `tools` (third-party SearchFilter) | none | 2 | 1 | 2026-01-20 |
| `static/build/App/romscripts/favorites/favsort.sh` | 5 / 3 | thin glue | Onion | GLO entry: `tools favsort`. | `game_list_options.sh` | `tools` | none | 2 | 1 | 2026-01-20 |
| `static/build/App/romscripts/favorites/favsort2.sh` | 5 / 3 | thin glue | Onion | GLO entry: `tools favsort2`. | `game_list_options.sh` | `tools` | none | 2 | 1 | 2026-01-20 |
| `static/build/App/romscripts/recents/clean_recents.sh` | 5 / 3 | thin glue | Onion | GLO entry: `tools recents --clean_all`. | `game_list_options.sh` | `tools` | none | 2 | 1 | 2026-01-20 |

### Features triggered from keymon and Tweaks

| Script | Lines / code | Class | Runs on | Role | Called by | External tools | Onion programs | Upstream commits | Since 2024 | Last change |
|---|---|---|---|---|---|---|---|---|---|---|
| `script/blue_light.sh` | 243 / 197 | own logic | Onion | Blue light filter: schedule check, RGB ramp, enable, disable, intensity. Subcommands `check`, `enable`, `disable`, `set_intensity`, `set_default`. | `runtime.sh:64-66`, `keymon.c:826-926`, `tweaks/actions.h:66-111` | `disp_init` (prebuilt), `/proc/mi_modules/mi_disp` | none | 5 | 2 | 2024-12-22 |
| `script/screen_recorder.sh` | 224 / 170 | own logic | Onion | Screen recording with ffmpeg: countdown, on-screen indicator, vibration, toggle and hard kill. | `keymon.c:816`, `tweaks/actions.h:416-437`, `tweaks/tools.h:166-183` | `ffmpeg`, `imgpop` (prebuilt), `disp_init` | cpuclock | 2 | 1 | 2024-02-24 |
| `script/app_sorter.sh` | 52 / 44 | own logic | Onion | Sorts the Apps tab by rewriting the `App` directory in label order. | `tweaks/tools.h:153-158` | `awk`, `sort` | none | 1 | 0 | 2023-12-11 |
| `script/cue_gen.sh` | 95 / 60 | own logic | Onion | Generates `.cue` files for `.bin` disc images. | `tweaks/tools.h:126`, `m3u_gen.sh:84` | `find`, `sed` | none | 6 | 1 | 2026-01-17 |
| `script/m3u_gen.sh` | 169 / 138 | own logic | Onion | Generates `.m3u` playlists for multi-disc games. Header credits gotbletu, adapted by the Onion team. | `tweaks/tools.h:131-137` | `find`, `sed` | prompt, infoPanel | 1 | 0 | 2023-12-11 |
| `script/miyoogamelist_gen.sh` | 108 / 68 | own logic | Onion | Generates `miyoogamelist.xml` with cleaned game names. | `tweaks/tools.h:148` | `sed`, `awk` | none | 4 | 2 | 2026-01-17 |
| `script/diagnostics/util_snapshot.sh` | 273 / 197 | own logic | Onion | Collects system, network and RetroArch state into a log bundle. | Tweaks: `tweaks/diags.h` lists every file in the directory that declares `menulabel` and `tooltip` | `iw`, `ifconfig`, `ping`, `df`, `dmesg`, `fbset` | none | 3 | 1 | 2026-01-17 |
| `script/diagnostics/util_netcheck.sh` | 420 / 328 | own logic | Onion | Network checks: ping, DNS, HTTP status of the services Onion uses, download tests. | Tweaks, same mechanism | `curl`, `wget`, `ping`, `nslookup`, `route`, `dmesg`, `lsmod` | none | 1 | 1 | 2026-01-17 |
| `script/diagnostics/util_exporter.sh` | 45 / 32 | thin glue (J) | Onion | Packs the log bundle into `log_export.7z`. | `util_snapshot.sh:43`, `util_netcheck.sh:412` | `7z` | none | 3 | 1 | 2026-01-17 |
| `src/packageManager/script/pacman_install.sh` | 43 / 33 | own logic (J) | Onion | Copies one package to the SD card while preserving the `label` and `imgpath` the user set in its `config.json`. | `packageManager/apply.h:51` through `system()` | `sed`, `awk`, `find` | none | 3 (6 with renames) | 0 | 2023-07-25 |
| `src/themeSwitcher/script/themes_extract_previews.sh` | 118 / 88 | own logic | Onion | Extracts preview images from theme archives, cached by checksum. | `themeSwitcher/installTheme.h:75` | `7z`, `md5sum` | none | 2 | 0 | 2023-03-20 |
| `src/themeSwitcher/script/themes_extract_theme.sh` | 63 / 46 | own logic | Onion | Extracts one theme archive into `Themes`. | `themeSwitcher/installTheme.h:181` | `7z`, `md5sum` | none | 2 | 0 | 2023-03-20 |

### Network services and OTA

| Script | Lines / code | Class | Runs on | Role | Called by | External tools | Onion programs | Upstream commits | Since 2024 | Last change |
|---|---|---|---|---|---|---|---|---|---|---|
| `script/network/update_networking.sh` | 744 / 628 | own logic | Onion | Network service manager: Wi-Fi, SMB, FTP, SSH, Telnet, HTTP file browser, hotspot, NTP and timezone, with saved state. Subcommands `check`, `<service> toggle`, `<service> authed`, `disableall`, `save`, `restore`, `full_reset`. | `runtime.sh:951`, `tweaks/network.h:216-232`, `easy-netplay_server_pokemon.sh:62` | `curl`, `jq`, `ntpdate`, `iw`, `hostapd`, `dnsmasq`, `dropbear`, `bftpd`, `filebrowser`, `smbd`, `telnetd`, `wpa_supplicant`, `udhcpc`, `hwclock` | bootScreen, playActivity | 18 (27 with renames) | 7 | 2025-01-19 |
| `script/network/wpsclient.sh` | 138 / 115 | own logic | Onion | WPS push-button Wi-Fi pairing with on-screen feedback. | `tweaks/network.h:334` | `wpa_cli` (stock), `udhcpc`, `imgpop` | none | 2 | 0 | 2023-10-18 |
| `script/network/hotspot_create.sh` | 100 / 73 | own logic | Onion | Starts the access point for netplay. | Sourced by the three netplay server scripts | `hostapd`, `dnsmasq`, `ifconfig`, `ip` | none | 1 | 0 | 2023-09-25 |
| `script/network/hotspot_join.sh` | 170 / 113 | own logic | Onion | Joins the netplay access point as a client. | Sourced by the three netplay client scripts | `wpa_supplicant`, `udhcpc`, `ping`, `ip` | none | 1 | 0 | 2023-09-25 |
| `script/network/hotspot_cleanup.sh` | 92 / 74 | own logic | Onion | Tears the hotspot down and restores the previous Wi-Fi state. | Sourced by the six easy-netplay scripts; run by `Netplay.sh:137` | `hostapd`, `dnsmasq`, `wpa_supplicant`, `udhcpc` | none | 1 | 0 | 2023-09-25 |
| `script/network/start_smbd.sh` | 6 / 4 | thin glue | Onion | Starts Samba and sets the password. | `update_networking.sh:201,221` | `smbd`, `smbpasswd` | none | 1 | 0 | 2023-07-15 |
| `script/network/telnetenv.sh` | 16 / 12 | thin glue | Onion | Login shell environment for Telnet. | `telnetd -l` in `update_networking.sh:336` | none of note | none | 1 (2 with renames) | 0 | 2023-06-30 |
| `script/ota_update.sh` | 251 / 204 | own logic | Onion | OTA update: checks GitHub releases, compares versions, downloads, runs `fsck.fat`, extracts and reboots into the installer. | "Onion OTA update" app `launch.sh` inside `st`; `update_networking.sh:111` at boot (`check`) | `curl`, `wget`, `jq`, `7z`, `fsck.fat`, `shellect.sh` | installUI (`--version`) | 17 | 4 | 2025-01-15 |
| `script/ota_bootstrap.sh` | 6 / 3 | thin glue | Onion | Pre-update hook; today it only unmounts MainUI. | Not run from disk: `ota_update.sh:102` downloads it from `raw.githubusercontent.com/OnionUI/Onion/main` and pipes it to `sh` | `umount` | none | 3 (5 with renames) | 0 | 2023-07-18 |

### Scraper and terminal menus

| Script | Lines / code | Class | Runs on | Role | Called by | External tools | Onion programs | Upstream commits | Since 2024 | Last change |
|---|---|---|---|---|---|---|---|---|---|---|
| `script/scraper/menu.sh` | 613 / 411 | own logic | Onion | Scraper menu and configuration (source, region, media type, Screenscraper account, background scraping), then runs the scrapers. | `Scraper.sh` romscript inside `st` | `jq`, `curl`, `shellect.sh` | none | 5 | 0 | 2023-10-17 |
| `script/scraper/scrap_screenscraper.sh` | 576 / 381 | own logic | Onion | Scrapes box art from Screenscraper: CRC and name matching, region order, download. | `scraper/menu.sh:476-478` | `curl`, `wget`, `jq`, `sqlite3`, `xcrc`, `openssl` | none | 7 | 2 | 2026-01-17 |
| `script/scraper/scrap_launchbox.sh` | 365 / 256 | own logic | Onion | Scrapes box art from Launchbox through the bundled SQLite databases. | `scraper/menu.sh:485-487` | `sqlite3`, `wget`, `jq` | jpg2png, pngScale | 6 | 2 | 2026-01-17 |
| `script/scraper/scrap_retroarch.sh` | 198 / 134 | own logic | Onion | Scrapes box art from the libretro thumbnails server. | `scraper/menu.sh:494-496` | `wget`, `jq` | pngScale | 5 | 2 | 2026-01-17 |
| `script/scraper/config_repair.sh` | 52 / 35 | own logic (J) | Onion | Rebuilds `scraper.json` when it is missing or invalid. | `scraper/menu.sh:611` | `jq` | none | 1 | 0 | 2023-09-03 |
| `script/file_selector.sh` | 51 / 40 | own logic (J) | Onion | Terminal file browser that returns the chosen file. | PDF Reader and Video Player `launch.sh`, inside the `st` terminal | `awk`, `shellect.sh` | none | 2 | 0 | 2022-12-12 |
| `script/shellect.sh` | 906 / 677 | vendored (J) | Onion | Terminal selection menu in pure shell. Reads as a vendored copy of the open-source `shellect` menu (comment "Stolen from shfm"); it carries no licence header and I did not check it against the original project. | `file_selector.sh`, `ota_update.sh`, `scraper/menu.sh`, `scrap_screenscraper.sh` (12 call sites) | `dd`, `stty` | none | 2 (3 with renames) | 0 | 2023-05-29 |

### Netplay

| Script | Lines / code | Class | Runs on | Role | Called by | External tools | Onion programs | Upstream commits | Since 2024 | Last change |
|---|---|---|---|---|---|---|---|---|---|---|
| `script/netplay/standard-netplay.sh` | 173 / 120 | own logic | Onion | Hosts or joins a RetroArch netplay session over the existing Wi-Fi. | `Netplay.sh:93,111` | `wpa_supplicant`, `ifconfig`, RetroArch | infoPanel | 2 | 0 | 2023-11-03 |
| `script/netplay/easy-netplay_server.sh` | 210 / 151 | own logic | Onion | Easy netplay host: hotspot, cookie file served over FTP, RetroArch as host. | `Netplay.sh:95` | `bftpd`, `udhcpc`, `xcrc`, RetroArch | infoPanel, pressMenu2Kill | 4 | 1 | 2024-05-09 |
| `script/netplay/easy-netplay_client.sh` | 544 / 378 | own logic | Onion | Easy netplay client: joins the hotspot, fetches the cookie, checks the rom and core, starts RetroArch. | `Netplay.sh:113` | `curl`, `xcrc`, `imgpop`, RetroArch | infoPanel, pngScale, pressMenu2Kill | 3 | 0 | 2023-11-03 |
| `script/netplay/easy-netplay_server_pokemon.sh` | 964 / 727 | own logic | Onion | Pokemon trade host (Game Boy, TGB Dual): exchanges saves over FTP and returns them afterwards. | `Netplay.sh:62` | `curl`, `7z`, `bftpd`, `hostapd`, `dnsmasq`, `xcrc`, `imgpop`, `arp`, `ping` | infoPanel, pngScale, pressMenu2Kill | 3 | 0 | 2023-11-03 |
| `script/netplay/easy-netplay_client_pokemon.sh` | 800 / 577 | own logic | Onion | Pokemon trade client (Game Boy). | `Netplay.sh:63` | `curl`, `bftpd`, `xcrc`, `imgpop` | infoPanel, pngScale, pressMenu2Kill | 3 | 0 | 2023-11-03 |
| `script/netplay/easy-netplay_server_pokemon_GBA.sh` | 299 / 227 | own logic | Onion | Pokemon trade host for GBA. | `Netplay.sh:67` | `curl`, `bftpd`, `udhcpc`, `imgpop`, `arp`, `ping` | infoPanel, pngScale, pressMenu2Kill | 1 | 1 | 2026-01-17 |
| `script/netplay/easy-netplay_client_pokemon_GBA.sh` | 246 / 183 | own logic | Onion | Pokemon trade client for GBA. | `Netplay.sh:68` | `curl`, `bftpd`, `imgpop` | infoPanel, pngScale, pressMenu2Kill | 1 | 1 | 2026-01-17 |

### Installer

All of these run before Onion's runtime starts, on the stock firmware's boot path. The 20 migration scripts are listed as a family below.

| Script | Lines / code | Class | Runs on | Role | Called by | External tools | Onion programs | Upstream commits | Since 2024 | Last change |
|---|---|---|---|---|---|---|---|---|---|---|
| `static/dist/miyoo/app/.tmp_update/install.sh` | 725 / 525 | installer | Stock firmware | The installer: fresh install or update, RetroArch install, config backup and restore, migrations. | `static/dist/miyoo/app/.tmp_update/updater` | `7z`, `unzip`, `md5sum` | installUI, prompt, infoPanel, bootScreen, batmon, keymon, detectKey, themeSwitcher, packageManager | 37 | 2 | 2024-12-24 |
| `static/dist/miyoo/app/.tmp_update/updater` | 14 / 9 | installer | Stock firmware | Runs `install.sh` with a log, then reboots. | `static/dist/miyoo/app/MainUI` | `reboot` | none | 3 | 0 | 2023-07-08 |
| `static/dist/miyoo/app/MainUI` | 42 / 27 | installer | Stock firmware | A shell script named `MainUI`, so stock firmware runs it in place of the launcher: moves the old system out of the way and starts the installer. | Stock firmware; `runtime.sh` `check_installer` (line 955) when Onion is already installed | `find`, `reboot` | installUI (`--version`) | 3 | 0 | 2023-05-29 |
| `static/dist/miyoo354/app/MainUI` | 3 / 2 | installer | Stock firmware | Redirects the Miyoo Mini Plus path to `miyoo/app/MainUI`. | Stock firmware | none of note | none | 1 (3 with renames) | 0 | 2023-07-08 |
| `static/dist/.tmp_update/updater` | 3 / 2 | installer (J) | Stock firmware | Placeholder `updater` shipped in the release zip: runs the placeholder `runtime.sh`. | Stock firmware at boot | none of note | none | 2 | 0 | 2023-06-19 |
| `static/dist/.tmp_update/runtime.sh` | 3 / 2 | installer (J) | Stock firmware | Placeholder `runtime.sh` shipped in the release zip: runs `miyoo/app/MainUI`, which is the installer script above. | `static/dist/.tmp_update/updater` | none of note | none | 1 (2 with renames) | 0 | 2023-06-19 |
| `script/drastic_migration.sh` | 32 / 24 | installer | Installer | Moves an old `Emu/drastic` install to the packaged DraStic. | `install.sh:287` | `7z` | none | 1 (6 with renames) | 1 | 2024-02-23 |

### Build and developer tooling

| Script | Lines / code | Class | Runs on | Role | Called by | External tools | Onion programs | Upstream commits | Since 2024 | Last change |
|---|---|---|---|---|---|---|---|---|---|---|
| `.github/create_fullres_files.sh` | 15 / 4 | build tooling | Build host | Creates the `full_resolution` marker files in packages. | `Makefile:108` | bash | none | 3 | 3 | 2024-12-23 |
| `.github/create_patch.sh` | 68 / 50 | build tooling | Build host | Downloads the latest release to build a patch zip. | `Makefile:267` | bash, `curl`, `wget`, `unzip` | none | 1 | 0 | 2022-09-02 |
| `.github/get_themes.sh` | 37 / 27 | build tooling | Build host | Downloads the featured themes into the build. | `Makefile:94` | bash, `wget`, `unzip` | none | 5 | 0 | 2023-12-13 |
| `static/packages/common/apply.sh` | 15 / 12 | build tooling | Build host | Copies `common/Emu` and `common/RApp` files (`advcommand.sh`) into every package. | `Makefile:103-104` | `find` | none | 2 | 0 | 2023-03-28 |
| `static/packages/common/auto_advmenu_rc.sh` | 63 / 43 | build tooling | Build host | Generates AdvanceMENU emulator entries from the packages. | `Makefile:105-106` | bash | none | 1 | 0 | 2023-03-28 |
| `src/installUI/test.sh` | 70 / 54 | build tooling | Developer | Manual test harness for installUI. | A developer by hand | `unzip`, `zip` | installUI | 2 | 0 | 2022-09-10 |
| `src/prompt/test.sh` | 42 / 27 | build tooling | Developer | Manual test harness for prompt. | A developer by hand | none of note | prompt | 3 | 0 | 2022-11-12 |

## Inventory by family

Per-package scripts and other groups of near-identical files. "Upstream commits (distinct)" counts commits that touched at least one file of the family.

| Family | Files | Lines | Min / median / max | Class | Shape | Called by | Upstream commits (distinct) | Since 2024 | Last change |
|---|---|---|---|---|---|---|---|---|---|
| `Emu/*/launch.sh` | 54 | 547 | 7 / 7 / 69 | MainUI contract | 48 of 54 are the same 7 lines but for the core name: `cd /mnt/SDCARD/RetroArch; ./retroarch -v -L <core>.so "$1"`. Bespoke: GBA gpSP (69), DraStic (57), MAME 2003-Plus (39), Ports (19), ScummVM (17), PICO-8 Fake8 (10). | MainUI, through `"launch": "launch.sh"` in the package `config.json`; the command line then passes through `runtime.sh` | 27 | 8 | 2026-01-20 |
| `RApp/*/launch.sh` | 75 | 708 | 7 / 7 / 121 | MainUI contract | 64 of 75 are the same RetroArch launcher. Bespoke: PICO-8 standalone (121), PCSX standalone (35), AdvanceMAME, OpenBOR, and a few with one extra line. | Same | 28 | 4 | 2024-02-18 |
| `App/*/launch.sh` | 21 | 240 | 2 / 6 / 54 | MainUI contract | 21 different scripts, 2 to 54 lines. Most `cd` and run one program (tweaks, themeSwitcher, playActivityUI, batteryMonitorUI, `st`, DinguxCommander). Guest Mode (54), FFplay (39) and Green (25) hold some logic of their own. | Same | 30 | 5 | 2026-01-17 |
| `static/build/App/PackageManager/launch.sh` | 1 | 3 | 3 / 3 / 3 | MainUI contract | One line: runs packageManager. | Same | 1 | 0 | 2022-09-02 |
| Migrations `script/migration/000NN_*.sh` | 20 | 417 | 3 / 10 / 138 | installer | 20 numbered one-shot scripts. 15 are 15 lines or fewer (`rm`, `mv`, `sed -i`, or a `patch_ra_cfg.sh` call). Larger: 12 overlay filter changes (138), 20 gpSP saves (55), 2 RetroArch config (37), 17 DraStic (36), 3 Ports move (20). Two call `playActivity migrate` and `playActivity fix_paths`. | `install.sh` `run_migration_scripts` (line 544), in numeric order, tracked in `config/migration_state` | 19 | 4 | 2026-01-20 |
| Game importers `import.sh`, `import_scummvm.sh` x2 | 3 | 441 | 112 / 164 / 165 | own logic | Scan a folder, generate shortcut files, refresh the list. The two ScummVM copies are near-identical (165 and 164 lines). | `.miyoocmd` shortcuts and package romscripts | 8 | 2 | 2026-01-20 |
| Ports back-ends `launch_retroarch.sh`, `launch_standalone.sh`, `launch_python2.sh` | 3 | 223 | 69 / 72 / 82 | thin glue (J) | Take the port settings as arguments, check the game data exists, set performance mode and audio, run the port. | The port files, which Ports `launch.sh` executes | 4 | 0 | 2023-10-17 |
| Port templates `*.notfound` | 3 | 66 | 22 / 22 / 22 | thin glue | 22-line settings blocks ending in a call to `launch_retroarch.sh`. Shell without `.sh`. | Ports `launch.sh`, once renamed by `import.sh` | 2 | 0 | 2023-12-17 |
| Shortcuts `~*.miyoocmd` | 4 | 21 | 4 / 4 / 9 | thin glue | 4 to 9 lines; `cd` and run an importer or ScummVM. Shell without `.sh`. | `runtime.sh` `launch_game` (line 392) runs any rom whose extension is `miyoocmd` | 4 | 0 | 2023-12-11 |
| Package romscripts | 9 | 86 | 5 / 5 / 24 | thin glue | 5 to 24 lines: a `scriptlabel` header and one call (importers, `clock`, `random.sh`, `run_advmenu.sh`). | `game_list_options.sh` `add_script_files` | 9 | 1 | 2026-01-20 |
| Package hooks `install.sh`, `uninstall.sh` | 7 | 42 | 2 / 5 / 9 | thin glue | 2 to 9 lines run when a package is added or removed. Not the stock-firmware `install.sh`. | `packageManager/fileActions.h:311-316` through `system()` | 7 | 0 | 2023-07-18 |
| `cpufreq.sh` | 4 | 10 | 2 / 3 / 3 | thin glue | 2 or 3 lines: set the CPU governor. | The package `launch.sh` next to it | 3 | 0 | 2023-02-02 |
| `advcommand.sh` | 3 | 18 | 6 / 6 / 6 | thin glue | 6 lines: forward to `bin/adv/advexec.sh`. The two under `common/` are copied into every package at build time. | AdvanceMENU | 2 | 0 | 2023-06-14 |
| Guest Mode `loadTime.sh`, `saveTime.sh` | 2 | 25 | 5 / 20 / 20 | thin glue | Save and restore the emulated clock around the profile switch. | Guest Mode `launch.sh` | 2 | 0 | 2023-06-30 |
| Random Game `random.sh` | 1 | 52 | 52 / 52 / 52 | own logic (J) | Runs randomGamePicker, parses its output, asks for confirmation through infoPanel, adds the game to the recents list. | Random Game `launch.sh` and romscript | 2 | 0 | 2023-12-28 |
| AdvanceMENU `xml_to_lst.sh` | 1 | 14 | 14 / 14 / 14 | thin glue (J) | 14-line helper inside the AdvanceMENU tools folder. | No caller found in the tree | 1 | 0 | 2023-03-28 |

## Scripts with the most own logic

Own-logic scripts ranked by code lines.

| Script | Lines / code | Functions | Upstream commits | Since 2024 | Last change |
|---|---|---|---|---|---|
| `script/netplay/easy-netplay_server_pokemon.sh` | 964 / 727 | 34 | 3 | 0 | 2023-11-03 |
| `runtime.sh` | 971 / 705 | 37 | 125 | 27 | 2026-01-20 |
| `script/network/update_networking.sh` | 744 / 628 | 37 | 18 (27 with renames) | 7 | 2025-01-19 |
| `script/netplay/easy-netplay_client_pokemon.sh` | 800 / 577 | 22 | 3 | 0 | 2023-11-03 |
| `script/game_list_options.sh` | 627 / 472 | 21 | 23 (26 with renames) | 4 | 2026-01-20 |
| `script/scraper/menu.sh` | 613 / 411 | 11 | 5 | 0 | 2023-10-17 |
| `script/scraper/scrap_screenscraper.sh` | 576 / 381 | 3 | 7 | 2 | 2026-01-17 |
| `script/netplay/easy-netplay_client.sh` | 544 / 378 | 13 | 3 | 0 | 2023-11-03 |
| `script/diagnostics/util_netcheck.sh` | 420 / 328 | 16 | 1 | 1 | 2026-01-17 |
| `script/scraper/scrap_launchbox.sh` | 365 / 256 | 3 | 6 | 2 | 2026-01-17 |
| `script/netplay/easy-netplay_server_pokemon_GBA.sh` | 299 / 227 | 17 | 1 | 1 | 2026-01-17 |
| `script/ota_update.sh` | 251 / 204 | 10 | 17 | 4 | 2025-01-15 |
| `script/blue_light.sh` | 243 / 197 | 9 | 5 | 2 | 2024-12-22 |
| `script/diagnostics/util_snapshot.sh` | 273 / 197 | 17 | 3 | 1 | 2026-01-17 |
| `script/netplay/easy-netplay_client_pokemon_GBA.sh` | 246 / 183 | 14 | 1 | 1 | 2026-01-17 |
| `script/screen_recorder.sh` | 224 / 170 | 11 | 2 | 1 | 2024-02-24 |
| `script/netplay/easy-netplay_server.sh` | 210 / 151 | 11 | 4 | 1 | 2024-05-09 |
| `script/m3u_gen.sh` | 169 / 138 | 1 | 1 | 0 | 2023-12-11 |
| `script/scraper/scrap_retroarch.sh` | 198 / 134 | 1 | 5 | 2 | 2026-01-17 |
| `Emu/SCUMM (ScummVM)/Emu/SCUMMVM/import_scummvm.sh` | 165 / 122 | 5 | 5 | 2 | 2026-01-20 |
| `RApp/SCUMM (ScummVM standalone)/RApp/scummvm/scripts/import_scummvm.sh` | 164 / 121 | 5 | 3 (5 with renames) | 1 | 2025-04-19 |
| `script/netplay/standard-netplay.sh` | 173 / 120 | 7 | 2 | 0 | 2023-11-03 |

## Scripts Upstream changes most

All 286 files, ranked by Upstream commits over the whole history (2021-12-26 to 2026-01-21, 1,278 commits on `upstream/main`).

| Script | Class | Upstream commits | Since 2024 | Lines added / deleted | Last change |
|---|---|---|---|---|---|
| `runtime.sh` | own logic | 125 | 27 | 1810 / 835 | 2026-01-20 |
| `static/dist/miyoo/app/.tmp_update/install.sh` | installer | 37 | 2 | 1267 / 542 | 2024-12-24 |
| `script/game_list_options.sh` | own logic | 23 (26 with renames) | 4 | 1060 / 433 | 2026-01-20 |
| `script/network/update_networking.sh` | own logic | 18 (27 with renames) | 7 | 1222 / 478 | 2025-01-19 |
| `script/ota_update.sh` | own logic | 17 | 4 | 434 / 183 | 2025-01-15 |
| `Emu/SCUMM (ScummVM)/Emu/SCUMMVM/launch.sh` | MainUI contract | 10 | 0 | 68 / 51 | 2023-10-17 |
| `script/scraper/scrap_screenscraper.sh` | own logic | 7 | 2 | 899 / 323 | 2026-01-17 |
| `Emu/Nintendo - DS (Drastic)/Emu/NDS/launch.sh` | MainUI contract | 6 | 4 | 83 / 26 | 2024-05-28 |
| `script/scraper/scrap_launchbox.sh` | own logic | 6 | 2 | 606 / 240 | 2026-01-17 |
| `script/cue_gen.sh` | own logic | 6 | 1 | 116 / 21 | 2026-01-17 |
| `bin/shutdown` | own logic | 6 | 0 | 94 / 9 | 2023-10-18 |
| `RApp/PICO-8 (PICO-8 standalone)/RApp/PICO-8/launch.sh` | MainUI contract | 5 | 4 | 132 / 10 | 2024-02-18 |
| `script/blue_light.sh` | own logic | 5 | 2 | 390 / 146 | 2024-12-22 |
| `script/scraper/scrap_retroarch.sh` | own logic | 5 | 2 | 360 / 162 | 2026-01-17 |
| `Emu/SCUMM (ScummVM)/Emu/SCUMMVM/import_scummvm.sh` | own logic | 5 | 2 | 227 / 62 | 2026-01-20 |
| `script/migration/00017_drastic_migration.sh` | installer | 5 | 1 | 78 / 42 | 2024-01-02 |
| `App/Guest Mode/App/Guest_Mode/launch.sh` | MainUI contract | 5 | 1 | 63 / 9 | 2026-01-17 |
| `.github/get_themes.sh` | build tooling | 5 | 0 | 43 / 6 | 2023-12-13 |
| `script/scraper/menu.sh` | own logic | 5 | 0 | 776 / 163 | 2023-10-17 |
| `Emu/Arcade (MAME 2003-Plus)/Emu/ARCADE/launch.sh` | MainUI contract | 5 (7 with renames) | 0 | 63 / 24 | 2023-05-29 |

Every script with two or more Upstream commits since 2024-01-01:

| Script | Class | Since 2024 | In 2025 | In 2026 | Last change |
|---|---|---|---|---|---|
| `runtime.sh` | own logic | 27 | 3 | 3 | 2026-01-20 |
| `script/network/update_networking.sh` | own logic | 7 | 2 | 0 | 2025-01-19 |
| `script/game_list_options.sh` | own logic | 4 | 1 | 2 | 2026-01-20 |
| `script/ota_update.sh` | own logic | 4 | 1 | 0 | 2025-01-15 |
| `Emu/Nintendo - DS (Drastic)/Emu/NDS/launch.sh` | MainUI contract | 4 | 0 | 0 | 2024-05-28 |
| `RApp/PICO-8 (PICO-8 standalone)/RApp/PICO-8/launch.sh` | MainUI contract | 4 | 0 | 0 | 2024-02-18 |
| `Emu/Nintendo - GBA (gpSP)/Emu/GBA/launch.sh` | MainUI contract | 4 | 0 | 1 | 2026-01-20 |
| `.github/create_fullres_files.sh` | build tooling | 3 | 0 | 0 | 2024-12-23 |
| `static/dist/miyoo/app/.tmp_update/install.sh` | installer | 2 | 0 | 0 | 2024-12-24 |
| `script/scraper/scrap_screenscraper.sh` | own logic | 2 | 0 | 1 | 2026-01-17 |
| `script/scraper/scrap_launchbox.sh` | own logic | 2 | 0 | 1 | 2026-01-17 |
| `script/blue_light.sh` | own logic | 2 | 0 | 0 | 2024-12-22 |
| `script/scraper/scrap_retroarch.sh` | own logic | 2 | 0 | 1 | 2026-01-17 |
| `Emu/SCUMM (ScummVM)/Emu/SCUMMVM/import_scummvm.sh` | own logic | 2 | 1 | 1 | 2026-01-20 |
| `script/miyoogamelist_gen.sh` | own logic | 2 | 0 | 1 | 2026-01-17 |
| `static/build/App/romscripts/Netplay.sh` | own logic | 2 | 0 | 2 | 2026-01-20 |
| `App/Gallery (Screenshot viewer)/App/Screenshots_Viewer/launch.sh` | MainUI contract | 2 | 0 | 0 | 2024-02-24 |
| `script/change_resolution.sh` | thin glue | 2 | 0 | 0 | 2024-02-24 |
| `script/remove_last_recent_entry.sh` | thin glue | 2 | 0 | 0 | 2024-01-07 |

Aggregate figures:

- 279 Upstream commits touched at least one shell file; 63 of them since 2024-01-01 and 17 since 2025-01-01.
- 48 commits since 2024-01-01 touched an own-logic script, 15 since 2025-01-01.
- `runtime.sh` by year: 8 in 2022, 90 in 2023, 21 in 2024, 3 in 2025, 3 in 2026.
- Commit `8f748d41` (2026-01-20) touched 22 shell files at once; in 15 of them it only added a `scriptinfo` header to a romscript, which is why many small scripts show a 2026 last-change date.
- `upstream/v4.5-dev` differs from `upstream/main` in two shell files only: `runtime.sh` and `install.sh` (30 insertions, 8 deletions, from the Miyoo Mini Flip commit `9bf8ccd3`).

## Renames worth knowing

`git log --follow` shows these moved, so a path-limited log undercounts them:

- `game_list_options.sh` was `script/gamemenu.sh`.
- `network/update_networking.sh` and `network/telnetenv.sh` were directly under `script/`.
- `patch_ra_cfg.sh` was `patch_ra_config.sh`.
- `shellect.sh` came from the PDF Reader package.
- `src/packageManager/script/pacman_install.sh` was `static/build/.tmp_update/script/pacman_install.sh`, and before that `static/build/App/PackageManager/install.sh`.
- `romscripts/Netplay.sh` and `romscripts/Scraper.sh` were under `romscripts/emu/`.
- Several packages were renamed, taking their `launch.sh` with them ("Ports collection" to "Ports Collection", and others).

## Shell without a `.sh` extension

15 files, all counted above:

- `static/build/.tmp_update/updater`, `bin/shutdown`, `bin/mainui_off_order`, `script/redirect/wpa_supplicant`
- `static/dist/.tmp_update/updater`, `static/dist/miyoo/app/.tmp_update/updater`, `static/dist/miyoo/app/MainUI`, `static/dist/miyoo354/app/MainUI`
- 3 Ports templates ending in `.notfound` and 4 shortcuts ending in `.miyoocmd` under `static/packages`

Generated at run time and not in the tree: `.tmp_update/cmd_to_run.sh` (written by MainUI as `/tmp/cmd_to_run.sh`, then moved and rewritten by `runtime.sh`; `advexec.sh` also writes it), `/tmp/scraper_script.sh` (written by `scraper/menu.sh`), and the `prompt` command file GLO creates with `mktemp` (`game_list_options.sh:249`). `runtime.sh` also runs any `*.sh` a user drops into `.tmp_update/startup` and `.tmp_update/checkoff`.

## External tools

Bundled binaries under `.tmp_update/bin` that scripts depend on:

- **`jq`**: `disp_csc_reset.sh`, `update_networking.sh`, `ota_update.sh`, `config_repair.sh`, `menu.sh`, `scrap_launchbox.sh`, `scrap_retroarch.sh`, `scrap_screenscraper.sh`, `Guest_Mode/launch.sh`, `NDS/launch.sh`
- **`sqlite3`**: `scrap_launchbox.sh`, `scrap_screenscraper.sh`
- **`curl`**: `util_netcheck.sh`, `easy-netplay_client.sh`, `easy-netplay_client_pokemon.sh`, `easy-netplay_client_pokemon_GBA.sh`, `easy-netplay_server_pokemon.sh`, `easy-netplay_server_pokemon_GBA.sh`, `update_networking.sh`, `ota_update.sh`, `menu.sh`, `scrap_screenscraper.sh`
- **`wget`**: `util_netcheck.sh`, `ota_update.sh`, `scrap_launchbox.sh`, `scrap_retroarch.sh`, `scrap_screenscraper.sh`
- **`7z`**: `util_exporter.sh`, `drastic_migration.sh`, `game_list_options.sh`, `00009_reset_smb_config.sh`, `00017_drastic_migration.sh`, `easy-netplay_server_pokemon.sh`, `ota_update.sh`, `themes_extract_previews.sh`, `themes_extract_theme.sh`, `install.sh`
- **Network daemons** (`hostapd`, `dnsmasq`, `dropbear`, `bftpd`, `smbd`, `filebrowser`, `ntpdate`, `iw`): `update_networking.sh`, the hotspot scripts and the netplay scripts.
- **Display and media** (`ffmpeg`, `imgpop`, `disp_init`, `xcrc`): `screen_recorder.sh`, `blue_light.sh`, `wpsclient.sh`, netplay and scraper scripts.
- **Stock firmware programs**: `/customer/app/jsonval` (reads `system.json`; 7 lines of `runtime.sh` use it), `/customer/app/axp_test`, `/customer/app/wpa_cli`, `audioserver`, `/etc/fw_printenv`.
- **Third-party programs built from `third-party/`**: `st` (Terminal), `kbinput`, `filter`, `tools` (SearchFilter).

The busybox applets the larger scripts lean on hardest are `awk` and `sed`, used as the JSON and config parser throughout (`system.json`, `state.json`, `config.json`, `retroarch.cfg`, core `.info` files).

## Facts that bear on other map decisions

- **OTA points at Upstream in two places, and one of them runs remote code.** `ota_update.sh:14` sets `GITHUB_REPOSITORY=OnionUI/Onion`. Separately, `ota_update.sh:102` downloads `ota_bootstrap.sh` from `raw.githubusercontent.com/OnionUI/Onion/main` and pipes it to `sh` on every update, whatever the repository variable says.
- **Other Upstream URLs in shell**: `diagnostics/util_netcheck.sh` tests downloads from `OnionUI/Themes` and `OnionUI/Ports-Collection`; `.github/create_patch.sh` and `.github/get_themes.sh` fetch from `OnionUI`.
- **Un-ported scripts still constrain Ports.** Three names are fixed by binaries that will not be ported (`mainui_off_order` in MainUI, `disp_csc_reset.sh` in `disp_init`, `change_resolution.sh` in the patched RetroArch), and `updater` is fixed by the stock firmware. The shape of `launch.sh` is parsed and edited by `runtime.sh` and `game_list_options.sh`, so whatever replaces those two must keep reading it.
- **Scripts are called with subcommands as an interface.** `blue_light.sh`, `screen_recorder.sh`, `update_networking.sh` and `m3u_gen.sh` are called from C with arguments (`toggle`, `check`, `enable`, `-md`). A C program ported to Rust can keep calling them unchanged.
- **Some logic exists twice.** `change_resolution.sh` repeats `change_resolution()` from `runtime.sh`; `get_info_value()` is defined in `runtime.sh`, `game_list_options.sh`, `build_ext_cache.sh` and `random.sh`; the choice between `recentlist.json` and `recentlist-hidden.json` is repeated in `runtime.sh`, `game_list_options.sh`, `remove_last_recent_entry.sh` and `random.sh`; the two `import_scummvm.sh` copies are near-identical.
- **Hardware branches that the Miyoo Mini Plus cannot exercise**: `runtime.sh`, `bin/shutdown`, `install.sh` and `game_list_options.sh` branch on model 283 (charger GPIO, forced volume, reboot instead of power-off, no networking).
- **Two scripts have no caller in the tree**: `script/dot-clean.sh` and `script/redirect/wpa_supplicant`.
- **Two own-logic scripts are adapted from outside work**: `m3u_gen.sh` credits gotbletu in its header, and `shellect.sh` reads as a vendored menu. Neither carries a licence header.

## Reproducing the numbers

```sh
git ls-files '*.sh' | wc -l                                   # 271
git log upstream/main --oneline -- <path> | wc -l             # Upstream commits
git log upstream/main --follow --oneline -- <path> | wc -l    # with renames
git log upstream/main --since=2024-01-01 --oneline -- <path>  # since 2024
git log upstream/main -1 --format=%as -- <path>               # last change
git grep -n -F '<script name>' -- src static Makefile third-party
strings static/build/.tmp_update/bin/MainUI-354-clean | grep -E 'cmd_to_run|off_order'
```
