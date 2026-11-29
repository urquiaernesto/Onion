# State of Upstream (`OnionUI/Onion`)

Research for ticket #7 of the map "Port Onion from C to Rust" (#4).
Snapshot taken on **2026-11-29** after `git fetch upstream`.

This file reports facts. It does not recommend a base for the migration; that decision belongs to a later ticket.

Each fact is marked:

- **[V]** verified by me against a primary source (the Upstream git history, or the GitHub API of `OnionUI/Onion` through `gh`).
- **[I]** inferred by me from verified facts.
- **[C]** a claim made by a third party in an Upstream thread. I verified that the claim was made, not that it is true.

Upstream PRs, issues and discussions are written as "upstream PR 1963" and so on. They live at `https://github.com/OnionUI/Onion/pull/<n>`, `/issues/<n>` and `/discussions/<n>`.

## Summary

- Upstream has merged nothing since **2026-02-07**. In the 295 days since then, 35 PRs were opened and 0 were merged. [V]
- `upstream/main` and `upstream/v4.5-dev` differ by 3 commits on one side and 4 on the other. They merge cleanly. The only `src/` difference is Miyoo Mini Flip support: 12 C files, +277/−26 lines. [V]
- 44 PRs are open: 29 against `main`, 15 against `v4.5-dev`. 17 of them touch `src/` C. Two fix memory bugs in `src/`: upstream PR 1963 (against `main`) and upstream PR 1939 (against `v4.5-dev`). [V]
- No maintainer has announced a 4.5 release, a date for it, or the end of the project. The last stable release is 4.3.1-1, from 2024-06-24. The lead maintainer wrote in July 2025 that most core maintainers "have moved on to other things, or at least are taking a hiatus". [V]
- Upstream changes to `src/` C arrive in short bursts separated by months of silence. Over the last three 12-month windows, `main` received 51, 19 and 6 commits touching `src/` C. [V]

## 1. Divergence between `upstream/main` and `upstream/v4.5-dev`

### Tips

| Ref | Commit | Committed | Note |
| --- | --- | --- | --- |
| `upstream/main` | `07505ea5` | 2026-01-21 | Also tag `latest`, pre-release "Onion V4.4.0-beta-20260120" [V] |
| `upstream/v4.5-dev` | `2bab767e` | 2026-02-07 | The last push to the whole repository (`pushed_at` 2026-02-07T05:06:44Z) [V] |
| merge base | `8f748d41` | 2026-01-20 | "Refactor save file handling and migration for gpSP and mGBA" (upstream PR 1880) [V] |
| fork `main` | `22a9c309` | — | `upstream/main` plus one docs commit [V] |
| fork `origin/v4.5-dev` | `2bab767e` | — | Identical to `upstream/v4.5-dev` [V] |

`git rev-list --left-right --count upstream/main...upstream/v4.5-dev` gives `3 4`. [V]

### Only on `main` (3 commits, all by Aemiii91, all on 2026-01-21)

| Commit | Subject | Touches |
| --- | --- | --- |
| `4bebf808` | Update version number to 4.4.0-beta-20260120 | `Makefile`, 1 line |
| `970aaef0` | Update gpSP to latest (upstream PR 1889) | `gpsp_libretro.so`, a binary core |
| `07505ea5` | Update RA_SUBVERSION in Makefile | `Makefile`, 1 line |

None of the three touches `src/` or a shell script. [V]

### Only on `v4.5-dev` (4 commits)

| Commit | Date | Author | Subject | Touches |
| --- | --- | --- | --- | --- |
| `edfc7a6b` | 2026-01-20 | Hippo (fengfrw) | Add MainUI-285 (upstream PR 1873) | 2 binaries: `MainUI-285-clean`, `MainUI-285-expert` (1,443,156 bytes each) |
| `a839e03b` | 2026-01-20 | Aemiii91 | Merge branch 'main' into v4.5-dev | Merge commit. Brings `main` up to `8f748d41` into the branch; no content of its own |
| `9bf8ccd3` | 2026-02-07 | Kurt Himebauch (xXJSONDeruloXx), merged by Sichroteph | feat: initial Miyoo Mini Flip compatibility; hardware detection, lid close events, lid close settings options (upstream PR 1860) | 12 `src/` C files (+277/−26), `runtime.sh`, `install.sh`, `miyoo285_system.json`; 15 files, +324/−34 |
| `2bab767e` | 2026-02-07 | GitHub Actions bot | 🎨 apply clang-format changes | `src/keymon/keymon.c`, `src/tweaks/menus.h`; formatting only |

[V] for every row.

### Net content difference

`git diff --stat upstream/main upstream/v4.5-dev` lists 19 files, +326/−36. [V]

- `src/` C, 12 files: `keymon/keymon.c` (248 lines, the bulk), `tweaks/menus.h`, `tweaks/actions.h`, `tweaks/reset.h`, `tweaks/tweaks.c`, `batmon/batmon.c`, `chargingState/chargingState.c`, `cpuclock/cpuclock.c`, and four headers in `common/system/` (`battery.h`, `device_model.h`, `keymap_hw.h`, `settings.h`).
- Shell, 2 files: `static/build/.tmp_update/runtime.sh` (28 lines) and `static/dist/miyoo/app/.tmp_update/install.sh` (10 lines).
- Data: `miyoo285_system.json` (new).
- Binaries: the two MainUI-285 files (new), and `gpsp_libretro.so` (older on `v4.5-dev`).
- `Makefile`: the two version lines.

`src/` C totals: 27,702 lines in 151 files on `main`; 27,953 lines in 151 files on `v4.5-dev`. [V]

Merging `main` into `v4.5-dev` produces no conflicts (`git merge-tree --write-tree`). [V]

Aemiii91 opened upstream PR 1883 "Merge v4.5-dev into main" on 2026-01-20. It is still an open draft. Its whole body is "Do not squash this." [V]

### What the MainUI-285 binaries are

- Sichroteph, on upstream PR 1860, 2025-11-13: Onion uses a 640x480 MainUI "to maintain retro compatibility with all community themes", and the Flip should use the MainUI 354 binaries. [V]
- fengfrw, on upstream PR 1873, 2026-01-18: the 285 binaries are the 354 binaries with the displayed model string changed to MY285, "and there is no other modification". [C]

## 2. Open PRs

44 open PRs. `gh pr list --state open` and the per-PR `files` endpoint are the sources. [V]

| Base | PRs | Lines | Drafts | Approved | Touch `src/` C |
| --- | --- | --- | --- | --- | --- |
| `main` | 29 | +13,674/−4,027 | 4 | 2 | 11 |
| `v4.5-dev` | 15 | +3,539/−138 | 0 | 0 | 6 |

By month opened: 3 in Feb–Mar 2024, 8 in Jan 2026, 3 in Feb, 2 in Mar, 1 in Apr, 2 in May, 2 in Jun, 1 in Jul, 15 in Sep, 3 in Oct, 4 in Nov 2026. [V]

Review state: [V]

- PRs against `main` report `REVIEW_REQUIRED` and merge state `BLOCKED`. PRs against `v4.5-dev` report no review decision and merge state `CLEAN`. [I]: `main` has a branch rule that requires a review and `v4.5-dev` does not.
- Two PRs are approved, both by thomasklemenc on 2026-01-31: upstream PR 1898 and upstream PR 1899. Neither was merged.
- One PR has changes requested: upstream PR 1460, by Aemiii91 on 2024-05-09.
- No open PR opened after 2026-02-07 has a review or a comment from an organisation member. The only comments on them come from their authors and from one user with no association.
- All 44 are reported `MERGEABLE` except upstream PR 1460 and upstream PR 1515, which conflict.

In the tables, "f" means files, age is in days on 2026-11-29, and "src C" means `.c` and `.h` files under `src/`.

### Against `main` (29)

| PR | Opened | Age | Author | Size | Touches | Review | Title |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1430 | 2024-02-16 | 1016 d | thomasklemenc | +661/−279, 19f | src C 14f +632/−278; shell 2f; build 1f; 1 PNG; 1 submodule | Copilot comment only | Rewrite Activity Tracker with theme support, add functionality to delete entries |
| 1460 | 2024-02-29 | 1003 d | thomasklemenc | +821/−0, 8f | src C 2f +793 (new program `emuSort`); build 3f; shell 1f | draft; changes requested | Add app to sort emulators in Games menu |
| 1515 | 2024-03-19 | 984 d | thomasklemenc | +251/−2, 9f | src C 4f +206 (new `libmainuihooks`); shell 2f; build 3f | draft; none | Add configurable clock overlay for MainUI |
| 1879 | 2026-01-20 | 312 d | Denellyne | +1331/−526, 18f | src C 14f +1309/−526 (new `sqlmon`, `benchmark`; `playActivity`, `gameSwitcher`); build 3f; shell 1f | draft; none | Overhaul the database so the connection don't close after every command |
| 1883 | 2026-01-20 | 312 d | Aemiii91 | +324/−34, 17f | The `v4.5-dev` content from section 1 | draft; none | Merge v4.5-dev into main |
| 1890 | 2026-01-21 | 311 d | neilsh | +71/−62, 1f | `Makefile` | none | build: Makefile hardening and maintainability improvements |
| 1891 | 2026-01-21 | 311 d | deleted account; branch commits by XK9274 | +1314/−2205, 12f | shell 12f | none | Refactor Easy Netplay scripts. |
| 1897 | 2026-01-22 | 310 d | Denellyne | +2/−0, 1f | src C 1f (`playActivity/playActivityDB.h`) | comments from a non-member | Set WAL journal mode and increase busy timeout |
| 1898 | 2026-01-23 | 309 d | neilsh | +750/−688, 7f | docs 6f | approved | docs: restructure FAQ into topic-based pages |
| 1899 | 2026-01-23 | 309 d | neilsh | +658/−2, 13f | tests and CI 12f (bats tests for shell scripts); docs 1f | approved | Add shell script integration testing infrastructure |
| 1911 | 2026-02-10 | 291 d | CodyNjos | +4/−4, 1f | docs | none | Fix typos in features documentation |
| 1912 | 2026-02-10 | 291 d | CodyNjos | +2/−2, 1f | docs | none | Update image alts to match links in README.md |
| 1914 | 2026-03-08 | 265 d | mlebedy | +3/−3, 1f | lang file | none | Fix typos in Hungarian translation |
| 1918 | 2026-03-17 | 256 d | MattCatz | +136/−13, 6f | shell 2f +86/−5; build and CI 3f; new submodule `third-party/desync` | none | Enable chunk based OTA updates |
| 1919 | 2026-04-08 | 234 d | mugwomp93 | +820/−11, 108f | RetroArch overlays and filters: 62 config files, 46 binaries | none | Update and add additional Perfect overlays, other overlays |
| 1920 | 2026-05-14 | 198 d | ff8k | +1/−1, 1f | docs | none | Update 09-pico-8-standalone.md |
| 1921 | 2026-05-15 | 197 d | aloven | +1/−0, 1f | src C 1f (`playActivity/playActivityDB.h`) | none | Fix pico8 activity covers |
| 1923 | 2026-06-02 | 179 d | sulewicz | +1829/−8, 17f | src C 7f +1287/−2 (new program `screenTime`; `tweaks`); tests and build 6f; docs 3f; shell 1f | none | Screentime feature. |
| 1924 | 2026-06-20 | 161 d | bomberman30 | +183/−0, 2f | lang files (Hebrew) | none | Add files via upload |
| 1927 | 2026-07-16 | 135 d | retroshelf-bot | +17/−0, 2f | docs | none | docs: add retroshelf to community apps |
| 1949 | 2026-09-12 | 77 d | handmade0octopus | +318/−14, 4f | src C 1f +243 (new program `pbpinfo`); shell 1f +66/−14; build 2f | none | Add PSX PBP metadata support to the Screenscraper scraper |
| 1950 | 2026-09-12 | 77 d | handmade0octopus | +383/−18, 6f | Same `pbpinfo.c` as 1949; shell 3f +131/−18; build 2f | none | Add option to discard embedded PBP art when scraping |
| 1954 | 2026-10-06 | 53 d | Architeg | +4/−0, 1f | docs | none | docs: add Miyoo Better Favorites to community apps |
| 1955 | 2026-10-11 | 48 d | matthewCmatt | +3/−0, 1f | docs | none | Add Retsend to community apps list |
| 1958 | 2026-10-30 | 29 d | RDeckard | +3573/−6, 6f | `cacert.pem` +3016; licence text +373; Python test +122; docs 2f; shell 1f +10/−6 | none | Use curl instead of wget for OTA updates |
| 1959 | 2026-11-02 | 26 d | zakijss | +34/−0, 1f | docs | none | docs: add MiniDeck to community apps |
| 1962 | 2026-11-15 | 13 d | jahodfra | +14/−1, 6f | binary core `tic80_libretro.so`; shell 2f; docs 1f; config 2f | none | Update TIC-80 core to 1.4.1, built for Cortex-A7 |
| 1963 | 2026-11-27 | 1 d | scasperino | +127/−140, 5f | src C 5f | none | Fix stack overflows and crashes in recent-list parsing (keymon, infoPanel, GameSwitcher) |
| 1964 | 2026-11-27 | 1 d | scasperino | +39/−8, 4f | docs and website config | none | docs: fix links and YouTube videos missing from the docs |

### Against `v4.5-dev` (15)

13 of the 15 are by robcodedev, opened on 2026-09-08 and 2026-09-10. None of the 15 has a review. [V]

| PR | Opened | Age | Author | Size | Touches | Title |
| --- | --- | --- | --- | --- | --- | --- |
| 1868 | 2026-01-14 | 318 d | Denellyne | +167/−4, 5f | shell 3f +116/−2 (`runtime.sh`, `game_list_options.sh`, new `handle_zip_roms.sh`); src C 2f +51/−2 (`gameSwitcher`) | Add support for extracting zip and 7z ROM files |
| 1910 | 2026-02-08 | 293 d | austinpresley | +1997/−5, 13f | shell 4f +1632 (new app); src C 1f +308 (new program `pinpad`); build 3f; `gpsp_libretro.so` | Kids Mode app |
| 1936 | 2026-09-08 | 81 d | robcodedev | +6/−0, 1f | src C 1f (`keymon/keymon.c`) | keymon: Refresh system state before acting on SELECT |
| 1937 | 2026-09-08 | 81 d | robcodedev | +1/−1, 1f | lang file | Fix json error in lt.lang |
| 1938 | 2026-09-08 | 81 d | robcodedev | +199/−38, 3f | src C 2f +106/−26 (`themeSwitcher`); shell 1f +93/−12 (in `src/themeSwitcher/script/`) | ThemeSwitcher: Load theme previews on demand |
| 1939 | 2026-09-08 | 81 d | robcodedev | +433/−48, 6f | src C 5f +430/−47 (`gameSwitcher`, `common/system/lang.h`); `en.lang` | GameSwitcher: Favorites toggle + fix crashes and game switching |
| 1940 | 2026-09-08 | 81 d | robcodedev | +613/−13, 7f | src C 1f +441 (new program `fbmode`); shell 3f +163/−13 (`runtime.sh`, `change_resolution.sh`, `install.sh`); build 2f | Improve framebuffer transitions and 640x480 handling |
| 1941 | 2026-09-08 | 81 d | robcodedev | +8/−1, 1f | `runtime.sh` | Clear `.forceKillRetroarch` before each launch |
| 1942 | 2026-09-08 | 81 d | robcodedev | +35/−0, 1f | `runtime.sh` | Keep ROM list positions on the card |
| 1943 | 2026-09-08 | 81 d | robcodedev | +14/−4, 1f | `runtime.sh` | Track icon reapply per device, not per card |
| 1944 | 2026-09-08 | 81 d | robcodedev | +2/−2, 1f | `runtime.sh` | Cap recents at 200 when toggling hidden games |
| 1945 | 2026-09-08 | 81 d | robcodedev | +5/−1, 1f | `runtime.sh` | Stop repatching retroarch.cfg on every launch |
| 1946 | 2026-09-08 | 81 d | robcodedev | +28/−8, 1f | `runtime.sh` | Overlap launch preparation |
| 1947 | 2026-09-10 | 79 d | robcodedev | +23/−8, 1f | `install.sh` | Shut the card down cleanly at the end of an install |
| 1948 | 2026-09-10 | 79 d | robcodedev | +8/−5, 1f | `runtime.sh` | Poll for the display driver at 100ms instead of 500ms |

### PRs that fix crashes or memory bugs in `src/`

The descriptions below come from the PR bodies. I read the bodies and the file lists; I did not review the diffs or reproduce the bugs. [V] that the PRs claim this; [C] that the fixes are correct.

- **Upstream PR 1963** (against `main`, +127/−140, 5 files). Stack buffer overflows: `common/system/state.h` parses `recentlist.json` with `strncpy` into 256-byte stack buffers, so a ROM whose path is 256 characters or longer crashes keymon, infoPanel and GameSwitcher. Also: an artwork path used as a `sprintf` format string in `gameSwitcher/gs_romscreen.h`; a file left open in `file_readLastLine()`; an unbounded read into 256 bytes in `common/system/screenshot.h`. The author reports AddressSanitizer runs on the host and tests on a Miyoo Mini Plus.
  The five files it changes are identical on `main` and `v4.5-dev`. [V]
- **Upstream PR 1939** (against `v4.5-dev`, +433/−48, 6 files). Mixed with a feature (a Favorites toggle). Memory and threading fixes in GameSwitcher: a use-after-free because `list_free()` leaves `item_count` and `items` stale; a handler that kept using a popup list its own callback had destroyed; a worker thread that mutated `ListItem` state and freed SDL surfaces while the main thread rendered them; a popup allocated for exactly four items with no bounds check in `list_addItem()`. It also fixes a race where `killall -9 retroarch` killed the newly launched game.

Other open PRs that fix defects in `src/` but not memory bugs: [V]

- Upstream PR 1936: keymon reads a stale cached `system_state`, so the SELECT → MENU shortcut fails intermittently.
- Upstream PR 1897: SQLite WAL mode and a longer busy timeout in `playActivityDB.h`; it closes upstream issue 1876. Upstream PR 1879 is a larger rewrite of the same area.
- Upstream PR 1921: a missing `return;` in `playActivityDB.h`.

### How much `src/` C is waiting

17 open PRs touch `src/` C: 11 against `main` (+5,120/−972) and 6 against `v4.5-dev` (+1,342/−75). [V]

Leaving out upstream PR 1883 (already counted in section 1) and counting the duplicated `pbpinfo.c` of upstream PRs 1949 and 1950 once, the backlog is 15 distinct changes, about +5,940/−1,020 lines of `src/` C. [I]

Seven of those add a new program under `src/`: `emuSort`, `libmainuihooks`, `sqlmon` and `benchmark`, `screenTime`, `pbpinfo`, `pinpad`, `fbmode`. [V]

Where the open PRs land in existing code: [V]

| Area | Open PRs |
| --- | --- |
| `src/common/` | 1430, 1460, 1515, 1879, 1883, 1939, 1963 |
| `src/gameSwitcher/` | 1430, 1868, 1879, 1939, 1963 |
| `src/playActivity*/` | 1430, 1879, 1897, 1921 |
| `src/tweaks/` | 1430, 1883, 1923 |
| `src/keymon/` | 1883, 1936 |
| `static/build/.tmp_update/runtime.sh` | 1515, 1868, 1879, 1883, 1923, 1940, 1941, 1942, 1943, 1944, 1945, 1946, 1948 |

## 3. Maintainer signals

### Who merged last, and when

- The last merge is upstream PR 1860 into `v4.5-dev`, by **Sichroteph**, on 2026-02-07. [V]
- The last merge into `main` is upstream PR 1889, by **Aemiii91**, on 2026-01-20 (commit dated 2026-01-21 in CET). [V]
- Since 2026-02-08: 35 PRs opened, 0 merged; 10 issues opened, 2 closed (GitHub search API). [V]
- The five PRs closed without merging since 2026-02-08 (upstream PRs 1874, 1903, 1908, 1934 and 1956) were each closed by their own author. [V]
- Last commit by each maintainer on any Upstream branch: Sichroteph 2026-02-07 (the clang-format commit generated on his merge), Aemiii91 2026-01-21, XK9274 2026-01-21, tGecko 2026-01-18, Schmurtz 2024-04-08. [V] The git author tGecko is the GitHub account thomasklemenc: his open PR 1430 comes from the Upstream branch whose commits are authored by tGecko. [I]
- Public members of the `OnionUI` organisation: Aemiii91, schmurtzm, Sichroteph, thomasklemenc. [V]
- Last comment by a member on any issue or PR: Aemiii91 on upstream issue 1534, 2026-03-24, to a volunteer: "sure, go for it! Please limit changes to actual fix, no AI slop." Before that, thomasklemenc on upstream PR 1038 on 2026-03-14. [V]
- The repository is not archived. It has 4,313 stars, 396 forks, 113 open issues and 44 open PRs. [V]
- Other repositories of the organisation: only `Ports-Collection` was pushed after February (2026-08-25). `dev-miyoomini-toolchain`, `onionui.github.io` and `RetroArch-patch` were last pushed in January 2026. [V]

### Releases

- Last stable release: **Onion V4.3.1-1**, 2024-06-24. GitHub still marks it "Latest". [V]
- The only release since: the rolling pre-release **Onion V4.4.0-beta-20260120**, tag `latest`, published by GitHub Actions on 2026-01-21, pointing at `07505ea5`. Its notes list changes going back to upstream PR 1620, so they cover everything since 4.3.1. [V]
- There is no 4.4 stable release and no 4.5 release, pre-release or tag. [V]
- No release notes, pinned issue, pinned discussion or Announcements post mentions 4.5 or a schedule. The pinned discussion is the 2022 welcome post. The newest Announcements post is from 2023-04-08. No issue is pinned. [V]

### Milestones

- `v4.5`: created 2026-01-18, no due date, no description. It holds two items: upstream PR 1860 (merged) and upstream PR 1868 (open). [V]
- `v4.4`: 30 open items and 12 closed, no due date; last updated 2026-01-17. [V]
- `v5.0`: created 2022; its description is "Will be the first release with an open MainUI (totally new open source user interface)". One open item, last updated 2022-09-15. [V]

### Statements by maintainers

- **Aemiii91**, upstream discussion 1839 "Project status — is OnionUI still actively maintained?", 2025-07-28: "I think most of the core maintainers have moved on to other things, or at least are taking a hiatus." Same day: "You're more than welcome to create PRs with improvements. We need to update RA again". [V]
  The RetroArch update he mentions landed in January 2026 (upstream PR 1870). [V]
- No member has posted in that discussion since. Users asked for a status again on 2026-04-28, 2026-06-11 and 2026-08-09, with no member reply. [V]
- **thomasklemenc**, upstream discussion 1894 "Onion and AI", 2026-01-25: "we welcome the use of LLMs and AI tools as *assistants* in development workflows, as we do so ourselves", "we will shortly put up guidelines of what is acceptable to us", and a request for single-issue fixes with "an actual attack vector, reproducible on real hardware" rather than large PRs. [V]
  No such guidelines are in the repository: the contributing page was last changed on 2023-10-04 and no `CONTRIBUTING` file exists at the root. [V]
- **Sichroteph**, upstream PR 1860, November 2025 to January 2026: tested the Flip PR "slowly as I struggle to find free time". [V]

### Statements by others in Upstream threads

- RdrSeraphim, upstream discussion 1839, 2026-06-18: "things have been dead in the internal dev discord since February", and a suggestion to move to a fork or another firmware. [C] I have no access to that Discord.
- robcodedev, upstream discussion 1952, 2026-09-26: published "Open MainUI 1.0", an open-source rewrite of the closed MainUI binary, "plain C11 on SDL 1.2", GPL-3.0, and wrote "PRs for `v4.5-dev` are coming in a few days." [V] that he said it.
  The repository `robcodedev/onionos-mainui-opensource` exists, is GPL-3.0, was pushed on 2026-11-28, and its latest release is "Open MainUI 1.1.1" of 2026-11-28. [V]
  No open Upstream PR adds it: the only open PR that touches MainUI binaries is upstream PR 1883. [V]
- Community forks named in those threads, with their last push: `Amiga500/Onion` (161 stars, default branch `release/4.5.0`, pushed 2026-11-28), `alvin-000/Onion` (Mini Flip work, 2026-09-15), `xXJSONDeruloXx/Onion` (hosts a build of upstream PR 1860, 2026-01-24), `RdrSeraphim/Onion` (2026-01-18). [V] for existence and dates; I did not read their code.

### Where it is heading

- The pattern in the history is: from 2025-01-19 to 2026-01-16 `main` received 15 commits, none touching src C (docs, configs, a RetroArch update). Then one burst on 2026-01-17 to 2026-01-21: 24 commits on `main`, a pre-release, a `v4.5` milestone, the `v4.5-dev` branch and the draft merge PR, almost all by Aemiii91. Then one merge by Sichroteph on 2026-02-07, then nothing. [V]
- Flip support was routed to `v4.5-dev` and not to `main`, and the merge PR from `v4.5-dev` to `main` was left as a draft. [V] The order this implies is: 4.4 from `main`, then 4.5 from `v4.5-dev`. No maintainer has written that down. [I]
- Whether and when either release happens is unknown. No primary source answers it. [V] that no source answers it.

## 4. Cadence of Upstream changes

### Method

`git log --no-merges upstream/main`, windowed by committer date. Upstream squash-merges PRs, so the committer date is the date the change landed. Commits whose subject contains "clang-format" (the formatting bot) are excluded. "src C" is `src/**/*.c` and `src/**/*.h`. "Shell" is every `*.sh` in the repository. Lines are additions/deletions within those paths. [V] for all numbers in this section.

### Twelve-month windows ending 2026-11-29, on `main`

| Window | All commits | Touch src C | Touch shell | Touch both | src C lines | Shell lines |
| --- | --- | --- | --- | --- | --- | --- |
| 2025-11-29 → 2026-11-29 | 24 | 6 | 10 | 3 | +237/−71 | +1,498/−190 |
| 2024-11-29 → 2025-11-29 | 61 | 19 | 19 | 7 | +4,926/−1,764 | +201/−142 |
| 2023-11-29 → 2024-11-29 | 170 | 51 | 62 | 22 | +4,919/−1,966 | +1,736/−392 |

On `v4.5-dev` the latest window has one more commit touching src C (7), with +514/−97 lines, because of Flip support.

### Calendar years, on `main`

| Year | All commits | Touch src C | Touch shell | Touch both | src C lines | Shell lines |
| --- | --- | --- | --- | --- | --- | --- |
| 2023 | 586 | 158 | 214 | 66 | +23,283/−12,243 | +15,111/−6,171 |
| 2024 | 151 | 43 | 47 | 12 | +2,209/−855 | +713/−344 |
| 2025 | 28 | 9 | 7 | 4 | +3,477/−1,460 | +62/−33 |
| 2026 (to 11-29) | 24 | 6 | 10 | 3 | +237/−71 | +1,498/−190 |

### Shape

- Changes come in bursts. Months with commits touching src C since December 2023: 2023-12 (18), 2024-01 (13), 2024-02 (3), 2024-05 (11), 2024-06 (3), 2024-08 (2), 2024-10 (1), 2024-12 (10), 2025-01 (9), 2026-01 (6). Every other month has none.
- One commit dominates the middle window: `13cebdf3` "GameSwitcher: Faster pause/resume + save menu" (upstream PR 1747), +3,201/−1,266 in 46 files. Without it that window is 18 commits, +1,725/−498.
- Between a third and a half of the commits that touch src C also touch a shell script in the same commit: 22 of 51, 7 of 19, 3 of 6.
- Shell commits concentrate on one file. Of the commits touching shell since 2023-11-29, 38 touch `static/build/.tmp_update/runtime.sh`. The next files have 8 (`script/network/update_networking.sh`) and 6 (`script/game_list_options.sh`, the DraStic `launch.sh`).
- The repository has 270 shell scripts with 15,489 lines, against 27,702 lines of src C. Only 5 shell scripts live under `src/`.

### Which programs change

Commits touching each `src/` directory, on `main`:

| Directory | Since 2023-11-29 | Since 2024-11-29 | Lines of C on `main` |
| --- | --- | --- | --- |
| `common` | 34 | 12 | 8,457 |
| `keymon` | 26 | 10 | 1,515 |
| `tweaks` | 24 | 9 | 4,362 |
| `gameSwitcher` | 18 | 8 | 2,109 |
| `batmon` | 10 | 5 | 657 |
| `infoPanel` | 8 | 4 | 838 |
| `bootScreen` | 5 | 4 | 88 |
| `prompt` | 4 | 4 | 360 |
| `playActivity` | 3 | 2 | 1,176 |
| `packageManager` | 3 | 1 | 1,426 |
| `randomGamePicker` | 3 | 2 | 441 |
| `themeSwitcher` | 2 | 2 | 695 |

Eleven more directories were touched once or twice in three years. `clock` (1,983 lines) was touched once; `batteryMonitorUI`, `gameNameList`, `playActivityUI`, `installUI` and others not listed were touched once or not at all.

### What the Fork should expect per year

All of this is [I].

- **If Upstream stays as it has been since February 2026**: nothing to re-port. Zero commits have landed in 295 days.
- **If Upstream repeats its last two years**: 6 to 19 commits per year touching src C, between about 300 and 2,200 changed lines in a normal year, with a single large refactor (about 4,500 changed lines) possible. They would arrive in one or two bursts of a few days, not spread over the year.
- **If a maintainer returns and works through the backlog**: up to 15 distinct src C changes, about 7,000 changed lines, 7 of them new programs. This is a one-off on top of the yearly figure.
- The activity levels of 2023 (158 commits touching src C) and early 2024 have not recurred since January 2025.
- Re-porting concentrates in four areas: `common`, `keymon`, `tweaks` and `gameSwitcher` account for 39 of the 68 directory touches since 2024-11-29.

## Sources

- Git: `upstream` remote (`https://github.com/OnionUI/Onion`), fetched 2026-11-29. Commands: `git log`, `git rev-list --left-right --count`, `git diff --stat`, `git merge-tree`, `git grep -c`, with the path filters described in section 4.
- GitHub REST and GraphQL API through `gh`, read-only, against `OnionUI/Onion`: open and merged PR lists, per-PR files, reviews and comments; releases; milestones; issue comments sorted by date; issue events; discussions 1839, 1867, 1894, 1933 and 1952; pinned issues and discussions; organisation repositories and public members.
- Repository metadata of the forks and projects named in section 3, read through the same API.

Not checked: the Onion Discord, Reddit, and GitHub Projects boards (the token lacks the `read:project` scope).
