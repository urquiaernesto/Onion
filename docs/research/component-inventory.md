# Third-party components on the card outside the Stock firmware and RetroArch

Research note. It inventories every program and shared library that Onion puts in `.tmp_update/bin` and `.tmp_update/lib` on the SD card and that Onion did not write, and asks, for each: which version ships, what the latest upstream version is, which known CVEs apply, whether it touches the network, and how hard it is to rebuild for the device. It ends with a ranked recommendation. RetroArch and the libretro Cores are out of scope; Stock's own libraries and Onion's own programs are listed separately at the end so the inventory is complete.

- **Date**: 2026-12-04
- **Subject**: the Fork's `main` at `8443024d` (`static/build/.tmp_update`, `static/dist`, `static/configs`, root `lib/`, `Makefile`, submodule pins). `static/build/miyoo/app/wpa_supplicant` is outside `.tmp_update` but is included because it is a network daemon that Onion ships.
- **Sources**: the binaries themselves (`readelf`, `strings`, Go build info), the git history of this repository, Upstream PRs read with `gh`, the projects' own release pages, tags and changelogs, NVD (API 2.0), GitHub's advisory database, and the projects' own security pages (curl `vuln.json`, OpenSSL, Samba, w1.fi, sqlite.org, ntp.org, FFmpeg, OpenSSH). Nothing was built or run on the device, and the device was not contacted.
- **Kinds of statement**, as in the sibling notes: **read** means I read it in a binary, in source, in git history or on a primary page; **claim** means a commit message, PR or doc says it and I did not verify it; **inference** means it is my conclusion.

## Answer in short

1. **36 third-party components ship** in `.tmp_update/bin` and `.tmp_update/lib` (plus `wpa_supplicant` in `miyoo/app`); the table below has one row each, with bundles (Samba, Parasyte, the PDF stack) counted as one. Almost all were dropped in as prebuilt binaries between 2022 and early 2024 and have not been touched since; none is built by the Fork's `Makefile` except `st` (submodule `third-party/Terminal`). **read**: `git log` per file, section 3.
2. **The device's glibc is 2.28**, with `libstdc++.so.6.0.25` (GCC 8). Every shipped dynamic binary needs at most `GLIBC_2.28`, which is consistent. **read**: the device scan (section 2) and `readelf -V` over all 617 ELF files in `static/build`.
3. **Five network services are opt-in, all off by default, all run as root, and all default to no authentication when switched on**: SSH (Dropbear, root with a blank password), FTP (bftpd, anonymous with write access to the card), HTTP (File Browser on port 80, `noauth`), Telnet (Stock BusyBox `telnetd`, no login), Samba (`onion`/`onion`, guest account `root`). VNC (port 5900) has no password at all. **read**: `update_networking.sh`, `static/configs/.tmp_update/config/*`, Onion's own docs.
4. **Two network clients run without being asked whenever Wi-Fi is on**: the OTA check (`curl -k` to `api.github.com`) and, if the clock toggle is on, the time sync (`curl` to `worldtimeapi.org` over plain HTTP, then `ntpdate`). **Every HTTPS call Onion makes disables certificate checks** (`curl -k`, `wget --no-check-certificate`), and the OTA bootstrap pipes a downloaded script into `sh`. That makes the TLS libraries' own CVEs secondary to the configuration: today anyone on the path can feed Onion any response. **read**: `ota_update.sh:102,116-118,191`, `update_networking.sh:111,531-542`.

**Ranked recommendation** (value of updating = exposure × staleness ÷ effort; reasoning in section 5):

| Rank | Component | Why |
|---|---|---|
| 1 | File Browser 2.26.0 → 2.63.23 | Listens on `0.0.0.0:80` as root over the whole card, `noauth` by default; 42 GitHub advisories cover 2.26.0, several critical; upstream ships a static `linux-armv7` binary, so effort is a download plus a config check. |
| 2 | Dropbear 2022.83 → 2026.94 | Root SSH, blank root password in no-auth mode, legacy algorithms (`diffie-hellman-group1-sha1`, `ssh-dss`); four years of server fixes (2024.84–2026.93); the source of the shipped `-MM` build is gone (404), so the next build has to be reproducible anyway. Easy build. |
| 3 | TLS client path: curl 8.1.0-DEV + OpenSSL 3.2.0-dev, and `wget` (OpenWrt uclient-fetch + mbedTLS 2.2.1) | Runs automatically; 60 curl advisories apply to 8.0.1/8.1.0, OpenSSL is a 2023 dev snapshot, mbedTLS 2.2.1 dates from 2015. The value is in shipping a CA bundle and removing `-k`/`--no-check-certificate` and the `curl | sh` bootstrap, and in retiring uclient-fetch/mbedTLS by moving its callers to curl (Upstream PR 1958 proposes this for OTA). Medium. |
| 4 | bftpd 3.7 (2012) → 6.7 | Anonymous write to the card when on; CVE-2020-6835 (heap off-by-one, CVSS 9.8), CVE-2017-16892, CVE-2020-6162 apply. Plain Makefile, easy. |
| 5 | wpa_supplicant 2.6 (2016, vendor build) → 2.12.1 | Always running when Wi-Fi is on; KRACK (CVE-2017-13077/-13078/-13079/-13080/-13081/-13086/-13087/-13088) and CVE-2018-14526 apply unless the vendor backported them, which cannot be checked. Medium–hard: MainUI drives it through `wpa_cli` and it must keep the `8188fu` driver working. |
| 6 | Samba 4.18.1 → 4.25.2 | Opt-in, LAN, root; CVE-2023-34966, CVE-2023-3961, CVE-2023-4091, CVE-2023-3347 apply to a standalone file server. Hard to cross-build (waf, krb5, GnuTLS). |
| 7 | jq 1.6 → 1.8.2 | Parses JSON fetched over unverified TLS; CVE-2024-23337, CVE-2025-48060, CVE-2026-32316, CVE-2026-33947, CVE-2026-39956 reach 1.6 by their stated ranges. Official `jq-linux-armhf` binary exists. Easy. |
| 8 | dnsmasq 2.89 / hostapd 2.10 | Only during netplay hotspot; dnsmasq has a 2026 batch of DNS/DHCP CVEs. Easy / medium. |
| 9 | 7-Zip 22.01 → 26.06 | Extracts OTA zips fetched over unverified TLS; CVE-2023-31102, CVE-2024-11477, CVE-2025-11001 class issues. Official `linux-arm` build. Easy. |
| 10 | LibVNCServer 0.9.14 → 0.9.15 | Opt-in, unauthenticated by design (Onion's docs say so); updating the library does not fix that. Easy. |
| 11 and below | ntpdate, rsync, sqlite3, OpenSSH `sftp-server`, iw/libnl, fsck.fat, and the local-media stacks (FFmpeg 2.4.14, ffmpeg/x264, poppler, Parasyte's Python 2.7, ScummVM, AdvanceMAME) | No listener, or input only from files on the card. Update opportunistically. |

Also worth doing, at no build cost: delete `libjbig2dec.so*` and `libgumbo.so*` (no ELF on the card or in the packages needs them) and decide what to do with the global `LD_LIBRARY_PATH` entry for `lib/parasyte` (section 4.26).

## 1. Inventory table

"Net" is network exposure on the device. "Build" is the cross-build difficulty for armhf Cortex-A7 against glibc 2.28 (section 2). Versions marked ~ are bounded, not exact.

| # | Component | Path(s) under `.tmp_update` | Shipped | Latest (2026-12-04) | CVEs that apply (selection; section 4) | Net | Build | Recommendation |
|---|---|---|---|---|---|---|---|---|
| 1 | File Browser | `bin/filebrowser` | 2.26.0, Go 1.21.0, static | v2.63.23 (2026-07-27) | 42 GHSA/CVE cover 2.26.0, e.g. CVE-2026-29188, CVE-2026-32760, CVE-2025-52903, CVE-2026-25890 | listens `0.0.0.0:80`, opt-in, root, `noauth` default | easy (official armv7 binary) | **update now** |
| 2 | Dropbear | `bin/dropbear` | 2022.83 (`-MM` fork) | 2026.94 (2026-07-23) | CVE-2026-35385 and CVE-2019-6111 (scp), CVE-2026-3706, 2026.90/.92 server fixes; CVE-2023-48795 not reachable (no chacha20) | listens :22, opt-in, root | easy | **update now** |
| 3 | OpenSSH `sftp-server` | `bin/sftp-server` | ~8.0–8.4, static | 10.6p2 | none specific to sftp-server found | via SSH only | medium | update with Dropbear |
| 4 | bftpd (+`bftpdutmp`) | `bin/bftpd`, `bin/bftpdutmp` | 3.7 (2012) | 6.7 (2026-07-08) | CVE-2020-6835, CVE-2017-16892, CVE-2020-6162, CVE-2025-11947 | listens :21, opt-in, root, anonymous | easy | **update** |
| 5 | Samba | `bin/samba/**` (12 programs), `lib/samba/**` (49 + 103 libraries) | 4.18.1 | 4.25.2 | CVE-2023-34966, -3961, -4091, -3347, -34968; CVE-2025-9640 (config-dependent) | listens :445, opt-in, root guest | hard | update when Samba is next touched |
| 6 | dnsmasq | `bin/dnsmasq` | 2.89 | 2.93 (2026-06-04) | CVE-2023-28450, CVE-2026-2291, CVE-2026-5172, CVE-2026-4893, CVE-2026-93007/-93008 | DHCP+DNS on `wlan1`, hotspot only | easy | update |
| 7 | hostapd (+`hostapd_cli`) | `bin/hostapd`, `bin/hostapd_cli` | 2.10 | 2.12.1 (2026-12-01) | 2024-1/2024-2/2026-5 do not apply to Onion's WPA-PSK config | AP on `wlan1`, hotspot only | medium | update with wpa_supplicant |
| 8 | wpa_supplicant, wpa_cli | `miyoo/app/` (outside `.tmp_update`) | 2.6 (vendor build) | 2.12.1 (2026-12-01) | KRACK set, CVE-2018-14526, w1.fi 2026-2 | always on with Wi-Fi | medium–hard | **update, carefully** |
| 9 | iw | `bin/iw` | 5.9 | 6.17 (2025-09-03) | none found | netlink only | easy | low priority |
| 10 | libnl-3, libnl-genl-3 | `lib/libnl-*.so.200` | 3.x (exact unknown) | 3.12.0 (2025-12-04) | none found | none | easy | with hostapd |
| 11 | ntpdate (NTP reference) | `bin/ntpdate` | 4.2.8p15 (built 2023-04-22) | 4.2.8p18 (2024-05-25) | CVE-2023-26551…-26554 (`mstolfp`, ntpq-side) | client, opt-in | easy | low priority |
| 12 | curl / libcurl | `bin/curl`, `lib/libcurl.so.4` | 8.1.0-DEV (`5fec927`, 2023-03-27) | 8.23.0 (2026-10-14) | 60 advisories list 8.0.1/8.1.0, e.g. CVE-2023-38545, -38039, -28319, -46218 | client, **automatic** | medium | **update + CA bundle** |
| 13 | OpenSSL 3 | `lib/libssl.so.3`, `lib/libcrypto.so.3`, `bin/openssl` | libs 3.2.0-dev (`864c70e`, 2023-03-27); CLI 3.1.0 | 4.1.1 (2026-12-01) | every 3.x advisory since 2023-03, e.g. CVE-2025-15467, CVE-2026-45447, CVE-2024-6119, CVE-2023-5363 | via curl, hostapd | medium | update with curl |
| 14 | OpenSSL 1.1.0i | `lib/libcrypto.so.1.1` | 1.1.0i (2018) | EOL branch | many | none (Parasyte Python only) | — | remove or leave to Parasyte |
| 15 | uclient-fetch (`wget`), libuclient, libubox, libustream-ssl | `bin/wget`, `lib/libuclient.so`, `lib/libubox.so`, `lib/libustream-ssl.so` | OpenWrt snapshot from a TrimUI Tina SDK (≈2017–2018) | rolling git | CVE-2019-5101, CVE-2019-5102, CVE-2020-7248 | client (OTA, scrapers) | medium | **retire** (move callers to curl) |
| 16 | mbedTLS | `lib/libmbedtls.so.10`, `libmbedx509.so.0`, `libmbedcrypto.so.0` | 2.2.1 (2015) | 4.3.0 (2026-11-16) | 81 NVD entries since 2016, e.g. CVE-2018-0487, CVE-2018-0488, CVE-2017-18187, CVE-2017-14032 | via `wget` | — | retire with #15 |
| 17 | jq | `bin/jq` | 1.6 (`1.6-dirty`, Brocky's Miyoo build) | 1.8.2 (2026-06-20) | CVE-2024-23337, CVE-2025-48060, CVE-2026-32316, CVE-2026-33947, CVE-2026-39956 | parses network JSON | easy | update |
| 18 | rsync | `bin/rsync` | 3.2.7-17-g0698ea9a | 3.5.2 (2026-11-03) | CVE-2024-12085…12088, CVE-2024-12747, the 2026 batch | client only, manual | easy | low priority |
| 19 | 7-Zip | `bin/7z` (also installer `bin/7z`) | 22.01 (2022-07-15) | 26.06 (2026-11-07) | CVE-2023-31102, CVE-2023-40481, CVE-2024-11477, CVE-2025-11001, CVE-2026-14266 | extracts downloaded OTA zips | easy | update |
| 20 | SQLite CLI | `bin/sqlite3` | 3.41.2 | 3.54.1 (2026-10-16) | CVE-2025-6965, CVE-2025-29087, CVE-2025-7458 | none | easy | low priority |
| 21 | SQLite library | `lib/libsqlite3.so*` (from root `lib/`) | 3.39.0 | 3.54.1 | as above, plus CVE-2022-46908 (CLI only) | none | easy | low priority (see sibling note) |
| 22 | FFmpeg (screen recorder) + x264 | `bin/ffmpeg`, `lib/libx264.so.155` | git `N-110759-gd815584755` (2023); x264 core 155 | FFmpeg 9.1 | many; input is the framebuffer | none | medium | low priority |
| 23 | ffplay (video player) | `bin/ffplay`, `bin/ffplay_16_9` (+ FFmpeg 2.4 libs in `lib/parasyte`) | 2.4.14 (2016) | FFmpeg 9.1 | the whole FFmpeg 2.4 tail (CVE-2016-10191/-10192 fixed in 2.4.14; later ones not) | none (local media) | medium | low priority |
| 24 | LibVNCServer + framebuffer-vncserver | `bin/vncserver`, `lib/libvncserver.so.1` | 0.9.14 | 0.9.15 (2024-12-22) | CVE-2026-32853, CVE-2026-32854 (affect ≤0.9.15) | listens :5900, opt-in, **no auth** | easy | low priority (auth is the real issue) |
| 25 | dosfstools `fsck.fat` | `bin/fsck.fat` | 4.2+git (2021-01-31) | 4.2 (2021-01-31) | none found | none | easy | none needed |
| 26 | Parasyte runtime | `bin/parasyte/*`, `lib/parasyte/**` | Python 2.7.18, FFmpeg 2.4.14 libs, libcurl 7.79.1, glibc 2.28 copy, Mesa, X11, cairo, glib … | Python 2.7 EOL 2020-01-01 | many | none, but on the global `LD_LIBRARY_PATH` | hard | leave; take off the global path |
| 27 | green (PDF reader) | `bin/green/` | unknown | unknown | — | none | medium | leave |
| 28 | poppler (+cpp, glib) | `lib/libpoppler*.so*` | 0.84.0 (2020) | 26.12.0 | many (local PDFs) | none | hard | leave |
| 29 | OpenJPEG | `lib/libopenjp2.so*` | 2.4.0 | 2.5.4 (2025-09-20) | several | none | easy | with poppler |
| 30 | Little CMS | `lib/liblcms2.so*` | 2.12 | 2.20 (2026-10-31) | several | none | easy | with poppler |
| 31 | jbig2dec | `lib/libjbig2dec.so*` | unknown | 0.20 (2023-09-14) | — | none | — | **delete** (unused) |
| 32 | gumbo | `lib/libgumbo.so*` | unknown | 0.10.1 (2015, last Google release) | — | none | — | **delete** (unused) |
| 33 | SDL_gfx | `lib/libSDL_gfx.so.15`, `lib/libSDL_rotozoom.so` | 2.0.x | 2.0.28 | none found | none | easy | leave |
| 34 | AdvanceMAME / AdvanceMENU | `bin/adv/*` | unknown, copyright 1999-2018 | v5.0 (2025-05-14) | none checked | none | medium | leave |
| 35 | ScummVM (standalone) | `bin/scummvm` | 2.7.0git (2022-10-24) | v2026.4.0 (2026-10-11) | none checked | none | medium–hard | leave |
| 36 | st (Terminal) | `bin/st` (built from submodule) | `OnionUI/app-Terminal@b8d6f98` (2023-09-03) | same repo, no newer commit | — | none | easy | leave |
| 37 | glibc pieces `libcrypt.so.1`, `libutil.so.1` | `lib/` | glibc from an OpenWrt/Linaro GCC 6.4 toolchain, version unknown | — | — | none | easy | replace with glibc 2.28's own |

Row 37 is a glibc fragment rather than a project; with it the table has 37 rows, of which 36 are third-party projects.

## 2. The target: Stock's glibc and the toolchains

| Fact | Kind | Source |
|---|---|---|
| The device has `/lib/libc-2.28.so`, `ld-2.28.so`, `libcrypt-2.28.so`, `libdl-2.28.so`, `libm-2.28.so`, `libpthread-2.28.so`, `libresolv-2.28.so`, `librt-2.28.so`, `libstdc++.so.6.0.25`, `libgcc_s.so.1`; no `libutil.so.1` | read | `integration/cores-1:docs/research/device-scan-2026-12-01/2-firmware-libs.txt` (scan over ssh on 2026-12-01, Onion 4.4.0.1) |
| Kernel 4.9.84, built 2023-06-28 by `alfchen` with `GNU Toolchain for the A-profile Architecture 8.2-2018-08`; firmware `miyoo_version=202306282128` | read | same scan, `0-cpu-busybox.txt`, `1-system.txt` |
| CPU: 2× Cortex-A7 (`0xc07`), `neon vfpv4 idiva idivt` | read | `0-cpu-busybox.txt` |
| Stock's BusyBox is 1.20.2, built 2019-06-02, with `telnetd`, `ftpd`, `httpd`, `tcpsvd` applets | read | `0-cpu-busybox.txt`; ADR 0006 on `integration/busybox-1` |
| Onion's toolchain image is `aemiii91/miyoomini-toolchain:latest` (GCC 8.3, Arm 8.3-2019.03) | read | `Makefile:51`; the sibling note `research/wifi-and-libraries:docs/research/sdl-sqlite-on-the-card.md` |
| The Fork also has a Debian 10 image with Debian's cross GCC 8.3 and glibc 2.28, native arm64, and `check-core.sh`, which refuses anything needing glibc > 2.28 or `GLIBCXX` > 3.4.25 | read | `third-party/cores/Dockerfile:1-24`, `third-party/cores/check-core.sh:56-67` |
| Every dynamic ELF in `static/build` needs at most `GLIBC_2.28`; the compilers recorded in `.comment` are Arm GNU 8.2/8.3/9.2, Debian 8.3.0, Debian 10.2.1 (static `sftp-server`) and OpenWrt/Linaro 6.4.1 | read | `readelf -V`/`-p .comment` over 617 ELF files (method below) |

**What that means for rebuilding (inference).** A C program with an autoconf or plain Makefile build, linked dynamically against glibc 2.28 with GCC 8.3, is "easy" here: the Fork already does this for BusyBox (`integration/busybox-1:third-party/busybox/build-busybox.sh`) and for Cores. "Medium" means extra libraries to build first, or a project whose current release wants a newer compiler. C++ projects must either stay within `GLIBCXX_3.4.25` or link `-static-libstdc++`, as the Cores recipe does. Go programs (File Browser) build with `CGO_ENABLED=0` and are static, so glibc does not matter. "Hard" means a large dependency tree or a build system that needs to run target code (Samba's waf).

## 3. Method

1. Listed `static/build/.tmp_update/{bin,lib}`, `static/dist/**/.tmp_update`, `static/configs/.tmp_update`, root `lib/` (copied into `.tmp_update/lib` by `Makefile:73` and the installer), `.gitmodules` and the `Makefile` targets that write into `.tmp_update/bin` (`Makefile:118-144` and `166-167` for Onion's own programs, `Makefile:194-195` for `st`).
2. Ran, in the Fork's `onion-cores-build` image (Debian 10, `arm-linux-gnueabihf-readelf`), over every ELF under `static/build`: `file`, `readelf -d` (SONAME, NEEDED, RPATH), `readelf -l` (interpreter), `readelf -p .comment`, `readelf -V` (newest `GLIBC_`/`GLIBCXX_`), `readelf -A`. The script was fed on stdin; the repository was mounted read-only.
3. Read version strings with `strings -a`, and parsed File Browser's Go build info (`\xff Go buildinf:` block) with a 15-line Python script run with `-I`.
4. Took provenance from `git log --follow` per file and the commit messages and Upstream PRs they cite (`gh pr view`).
5. Took latest versions from GitHub releases/tags (`gh api`), `git ls-remote --tags` on the projects' own repositories (git.samba.org, thekelleys.org.uk, w1.fi, git.busybox.net, gitlab.freedesktop.org, github.com/FFmpeg, openssh-portable), and the projects' download pages (ntp.org, sqlite.org, kernel.org, SourceForge for bftpd, w1.fi/releases).
6. Took CVEs from the projects' own security pages where they exist (curl `https://curl.se/docs/vuln.json`, `https://openssl-library.org/news/vulnerabilities/`, `https://www.samba.org/samba/history/security.html` and the per-CVE announcements, `https://w1.fi/security/`, `https://www.sqlite.org/cves.html`, `https://www.ntp.org/support/securitynotice/`, `https://ffmpeg.org/security.html`, `https://www.openssh.com/security.html`, Dropbear's `CHANGES`), GitHub's advisory database (`gh api /advisories?affects=github.com/filebrowser/filebrowser/v2`), the Go vulnerability database (`https://vuln.go.dev/ID/GO-…json`), and otherwise NVD's API (`https://services.nvd.nist.gov/rest/json/cves/2.0?keywordSearch=…`). Downloads went to a fresh scratch directory; nothing downloaded was executed.
7. Network exposure: read `runtime.sh`, `script/network/update_networking.sh`, `script/ota_update.sh`, the scraper and netplay scripts, `src/tweaks/network.h`, the default config files in `static/configs/.tmp_update/config/`, and Onion's own user docs in `website/docs/07-apps/03-network-features/`.

## 4. Components

### 4.0 How the network services are switched on

| Fact | Kind | Source |
|---|---|---|
| Each service is a flag file `.tmp_update/config/.<name>State`; `flag_enabled` is `[ -f "$sysdir/config/.$flag" ]` | read | `update_networking.sh:710-713` |
| The defaults shipped in `static/configs/.tmp_update/config/` contain no `.sshState`, `.ftpState`, `.httpState`, `.smbdState`, `.telnetState`, `.ntpState` or `.auth*State`; Tweaks reads them with `config_flag_get` | read | `ls -la static/configs/.tmp_update/config/`; `src/tweaks/network.h:58-69` |
| So every service, and the clock sync, is **off by default** and **without authentication** the first time it is switched on | inference from the two rows above | — |
| At every networking check, `check` starts each service whose flag is set, provided Wi-Fi is on | read | `update_networking.sh:76-84` |
| `/etc/passwd` is bind-mounted from `config/passwd` at boot; `root`'s hash `qdGt8T0XjiWXI` is DES-crypt of the empty string and `onion`'s `a8wphFnlBn9kM` is DES-crypt of `onion` | read | `runtime.sh:30-32`; `static/configs/.tmp_update/config/passwd`; checked with `perl -e 'print crypt("", "qd")'` |
| Onion's docs give `onion`/`onion` for SSH, FTP and Samba, `admin`/`admin` for File Browser with auth on, and say that with SSH auth off "you can connect with the username `root` and no password"; Telnet has no authentication; VNC "there is no password and no encryption" | claim | `website/docs/07-apps/03-network-features/03-ssh-sftp.md:48-49,88`, `01-samba-file-sharing.md:35`, `02-http-file-server.md:47`, `05-telnet.md:41`, `07-vnc-server.md:61` |
| Whenever Wi-Fi is up and no update was checked this boot, `ota_update.sh check` runs in the background; it calls `curl -k -s https://api.github.com/repos/$GITHUB_REPOSITORY/releases/…` | read | `update_networking.sh:107-112`; `ota_update.sh:14,23-31,116-118` |
| A manual OTA run executes `curl -k -s https://raw.githubusercontent.com/$GITHUB_REPOSITORY/main/static/build/.tmp_update/script/ota_bootstrap.sh \| sh` and downloads the release with `wget --no-check-certificate` | read | `ota_update.sh:101-103,191` |
| With the clock toggle on, time comes from `curl -s http://worldtimeapi.org/api/ip.txt` (plain HTTP), then `curl -k` to `timeapi.io` and `api.ipify.org`, then `ntpdate -t 3 -u time.google.com` | read | `update_networking.sh:531-571` |
| The scrapers call `curl -k` and `wget --no-check-certificate` or plain `http://` | read | `scraper/menu.sh:65`, `scrap_screenscraper.sh:110,510`, `scrap_launchbox.sh:318`, `scrap_retroarch.sh:164-168` |
| Upstream PR 1958 (2026-10-30, open) proposes "Use curl instead of wget for OTA updates" and adds a `cacert.pem` | read | `research/upstream-state:docs/research/upstream-state.md:129` |

### 4.1 File Browser

| Fact | Kind | Source |
|---|---|---|
| `bin/filebrowser` is a 14.8 MB static ARM ELF built with `go1.21.0`, main module `command-line-arguments`, `github.com/filebrowser/filebrowser/v2 (devel)` | read | Go build info; `readelf` |
| Updated "to version 2.26 from version 2.23" in `14b4be9f` (Upstream PR 1309, 2023-12-11), linking `https://github.com/filebrowser/filebrowser/releases/tag/v2.26.0` (published 2023-11-02) | claim (version); read (commit) | `git log`; `gh api repos/filebrowser/filebrowser/releases/tags/v2.26.0` |
| Started as `filebrowser -p 80 -a 0.0.0.0 -r /mnt/SDCARD -d config/filebrowser/filebrowser.db`; with auth off the method is `noauth` | read | `update_networking.sh:352-392` |
| Latest: v2.63.23 (2026-07-27); upstream publishes `linux-armv7-filebrowser.tar.gz` | read | `gh api repos/filebrowser/filebrowser/releases/latest` |
| GitHub lists 45 advisories for the module; the ranges of 42 include 2.26.0, among them CVE-2026-29188 (critical, TUS delete bypasses permission, < 2.61.1), CVE-2026-32760 (critical, signup grants admin, < 2.62.0), CVE-2026-54088 (critical, pre-auth command injection via auth hook, < 2.63.6), GHSA-6jqf-mv7m-3q7p (critical, request smuggling via dependency, < 2.45.2), CVE-2025-52903/-52904/-52995 (command execution, < 2.33.10), CVE-2026-25890 (path-based ACL bypass, < 2.57.1) | read | `gh api /advisories?affects=github.com/filebrowser/filebrowser/v2` |
| Go 1.21.0's `net/http` has CVE-2023-39325 (fixed 1.21.3) and CVE-2023-45288 (fixed 1.21.9), both HTTP/2 | read | `https://vuln.go.dev/ID/GO-2023-2102.json`, `GO-2024-2687.json` |

**Reachability (inference).** In `noauth` mode every visitor on the LAN is the admin user, with full read/write over `/mnt/SDCARD` as root; most advisories are about privilege boundaries between File Browser users, which `noauth` does not have, so they matter when the user turns auth on. The Go HTTP/2 issues do not apply: File Browser serves plain HTTP here, and Go negotiates HTTP/2 only over TLS by default. The hook and command-runner advisories (CVE-2026-54088, CVE-2025-52903) are the ones that turn a File Browser account into a shell. **Build: easy**: use the upstream `linux-armv7` release; check that `config set --branding.*` and `--auth.method=noauth|json` (`runtime.sh:72-77`, `update_networking.sh:385-389`) still work on the existing `filebrowser.db`.

### 4.2 Dropbear

| Fact | Kind | Source |
|---|---|---|
| `bin/dropbear` identifies as `SSH-2.0-dropbear_2022.83-MM`, built with Arm GNU 8.3-2019.03, needs `libutil.so.1`, `libcrypt.so.1`, `GLIBC_2.28` | read | `strings`, `readelf` |
| Onion paths are compiled in: host keys in `/mnt/SDCARD/.tmp_update/etc/dropbear/`, `sftp-server` at `/mnt/SDCARD/.tmp_update/bin/sftp-server`, and a login `PATH`/`LD_LIBRARY_PATH` that includes `.tmp_update/lib/parasyte` | read | `strings` |
| Added in `285dce19` (Upstream PR 1189, 2023-10-17): "built from dropbear 2022.83 (current one is built on 2017.75)… Source and build instructions can be found [here](https://github.com/tGecko/dropbear)" | claim | `gh pr view 1189 --repo OnionUI/Onion` |
| `github.com/tGecko/dropbear` returns 404 today; the earlier 2017.75 build came from `anzz1/dropbear-embedded` branch `miyoomini` (last push 2023-06-02) | read | `gh api repos/tGecko/dropbear`; `gh api repos/anzz1/dropbear-embedded/branches` |
| Run as `dropbear -R -B` (auth off: blank passwords accepted, so `root` logs in with none) or `dropbear -R` | read | `update_networking.sh:287,302-312` |
| Offers `diffie-hellman-group1-sha1`, `ssh-dss`, `hmac-sha1`, `aes128-cbc` besides modern algorithms; no `chacha20-poly1305` string | read | `strings` |
| Latest: 2026.94 (2026-07-23) | read | `gh api repos/mkj/dropbear/releases`; `CHANGES` at `DROPBEAR_2026.94` |
| Security fixes since 2022.83 per `CHANGES`: 2024.84 adds Strict KEX against CVE-2023-48795 (Terrapin; Dropbear says only chacha20-poly1305 is affected); 2025.88 fixes CVE-2025-47203 (dbclient only); 2025.89 fixes CVE-2025-14282 (affects 2024.84–2025.88, not 2022.83); 2026.90 fixes forced-command bypass with `-t`, non-blocking `authorized_keys`, scp CVE-2019-6111 and CVE-2026-35385, an out-of-bounds `close()`; 2026.92 forbids `-B` with `-t` and fixes long `authorized_keys` lines; 2026.93 fixes an X11-forwarding use-after-free (X11 not built by default); NVD also lists CVE-2026-3706 (curve25519 range check, "up to 2025.89") | read | `dropbear_CHANGES` lines 1-300, 396-455; NVD |

**Reachability (inference).** Terrapin (CVE-2023-48795) needs chacha20-poly1305 in Dropbear's own words, and this build has no such string, so it most likely does not apply; the scp and `authorized_keys` fixes apply only if the user uses scp or keys. The weak algorithms and the blank-password root login are configuration, not CVEs, and a rebuild is the moment to drop them. **Build: easy** (autoconf, bundled libtomcrypt); the Onion-specific paths go in `localoptions.h`, and the `-MM` changes have to be reconstructed from the binary's strings because the source is gone.

### 4.3 OpenSSH `sftp-server`

| Fact | Kind | Source |
|---|---|---|
| Static ARM ELF, `GCC: (Debian 10.2.1-6) 10.2.1 20210110`, no version string | read | `readelf`, `strings` |
| Its extensions are `posix-rename`, `statvfs`/`fstatvfs`, `hardlink`, `fsync`, `lsetstat` and not `limits@openssh.com`; in `openssh-portable` `lsetstat` first appears at `V_8_0_P1` and `limits` at `V_8_5_P1` | read | `strings`; `sftp-server.c` at tags `V_7_9_P1`…`V_8_8_P1` via `gh api` |
| So it is OpenSSH 8.0–8.4; Debian 11's GCC 10.2.1 points at Debian 11's OpenSSH 8.4p1 | inference | — |
| Added in `59d2a85c` (2023-06-01): "sft-server bin that allows SFTP connections with the master password" | claim | commit message |
| Latest: `V_10_6_P2` | read | `git ls-remote` |
| OpenSSH's security page lists no sftp-server issue after 7.6 | read | `https://www.openssh.com/security.html` |

Not a listener on its own; Dropbear runs it after login. **Build: medium** (static build of one program from openssh-portable without OpenSSL). Rebuild it together with Dropbear.

### 4.4 bftpd

| Fact | Kind | Source |
|---|---|---|
| `bin/bftpd` prints `Bftpd version %s` with the adjacent string `3.7`; built with Arm GNU 8.3 in `/opt/miyoomini-toolchain` | read | `strings -a -n 3` (lines 597-598) |
| bftpd 3.7 was published 2012-02-20; latest 6.7, 2026-07-08 | read | `https://sourceforge.net/projects/bftpd/files/bftpd/` |
| Added in `eaa9bd68` (2023-03-20, "Ftp server in pacman packages"); `bftpdutmp` since `ba4ba05d` (2022-09-02) | read | `git log` |
| No-auth config: user `anonymous`→`ftp`, `ANONYMOUS_USER="yes"`, "Any password fits", STOR/DELE/MKD/RMD allowed, chroot `/mnt/SDCARD/`; auth config: `onion` only, `root` denied | read | `static/configs/.tmp_update/config/bftpd.conf`, `bftpdauth.conf` |
| Also started by the Pokémon netplay scripts over the hotspot | read | shell inventory note, `research/shell-inventory:docs/research/shell-inventory.md:151-156` |
| CVEs affecting 3.7 by their stated ranges: CVE-2017-16892 (memory leak in rename, < 4.7), CVE-2020-6835 (heap off-by-one in transfer error checking, < 5.4, CVSS 9.8), CVE-2020-6162 (out-of-bounds read, reported on 5.3), CVE-2025-11947 (`expand_groups`, up to 6.2, local config) | read | NVD keyword search `bftpd` |

**Build: easy** (configure + make; needs only `libcrypt`). Exposure: opt-in, plaintext, root, anonymous write.

### 4.5 Samba

| Fact | Kind | Source |
|---|---|---|
| `smbd`, `smbpasswd`, ten `libexec/samba/rpcd_*`/`samba-*` daemons, and 152 libraries (49 in `lib/samba`, 103 in `lib/samba/private`); every library exports symbols versioned `SAMBA_4.18.1_SAMBA4` | read | `strings`, `ls` |
| Bundled dependencies include MIT Kerberos (`libkrb5.so.3`, `libgssapi_krb5.so.2`), GnuTLS 3.6.x (newest symbol version `GNUTLS_3_6_14`), nettle (`NETTLE_8`), gmp, jansson, ncurses | read | `strings` |
| Added in `67fc5a66` (Upstream PR 973, 2023-07-10) | read | `git log` |
| Started by `start_smbd.sh` with the Onion password set for user `onion`; `smb.conf` has `guest account = root`, `server role = standalone server`, shares `public = 1`, `writable = 1`, `valid users = onion`; no `check password script`, no printers | read | `script/network/start_smbd.sh`, `static/configs/.tmp_update/config/smb.conf` |
| Latest: `samba-4.25.2` | read | `git ls-remote https://git.samba.org/samba.git` |
| Samba advisories after 4.18.1: 2023-07 (CVE-2022-2127, CVE-2023-3347, CVE-2023-34966, CVE-2023-34967, CVE-2023-34968; fixed 4.18.5), 2023-10 (CVE-2023-3961, CVE-2023-4091, CVE-2023-4154, CVE-2023-42669, CVE-2023-42670; fixed 4.18.8), 2025-10 (CVE-2025-10230, CVE-2025-9640), 2026-05 (CVE-2026-4408, CVE-2026-4480, CVE-2026-2340, CVE-2026-3012, CVE-2026-3238, CVE-2026-1933), 2026-07 (CVE-2026-6949, -58216, -58218, -58221, -58222, -58224), 2026-10 (CVE-2026-109411), 2026-11 (CVE-2026-120377) | read | `https://www.samba.org/samba/history/security.html` and each `security/CVE-….html` |

**Reachability (inference, from each announcement's subject and Onion's `smb.conf`).** Apply: CVE-2023-34966 (Spotlight `mdssvc` infinite loop; Onion ships `rpcd_mdssvc`), CVE-2023-34968 (Spotlight path disclosure), CVE-2023-3961 (pipe names reach Unix sockets), CVE-2023-4091 (truncate through a read-only open), CVE-2023-3347 (SMB2 signing). Do not apply: the AD DC, KDC, DNS, WINS, CTDB, WORM, Ceph and GPO issues; the two 2026 unauthenticated RCEs (CVE-2026-4408 needs a `check password script` with `%u`; CVE-2026-4480 needs a print command with `%J`); CVE-2025-9640 only with `vfs_streams_xattr`. CVE-2026-1933 (reparse points) was not assessed. **Build: hard**: waf cross-compiling needs a cross-answers file, and the dependency tree (Kerberos, GnuTLS, nettle, gmp, talloc/tevent/tdb/ldb) is large; a minimal file-server-only configuration helps.

### 4.6 dnsmasq and 4.7 hostapd (netplay hotspot)

| Fact | Kind | Source |
|---|---|---|
| `bin/dnsmasq` is `dnsmasq-2.89`; `bin/hostapd`/`hostapd_cli` are v2.10 ("Copyright (c) 2004-2022"), linked to `libnl-3`, `libnl-genl-3`, `libssl.so.3`, `libcrypto.so.3` | read | `strings`, `readelf` |
| Both added in `d937d44f` (2023-05-29); `hostapd_cli` in `a75d37a4` (2023-07-18) | read | `git log` |
| They run only for the hotspot, on `wlan1`: `dnsmasq --conf-file=config/dnsmasq.conf -u root` (DHCP 192.168.100.101–200, `no-resolv`, DNS port not disabled), `hostapd -i wlan1 config/hostapd.conf` (`wpa=2`, `WPA-PSK`, fixed passphrase `onionos+`, no SAE, no RADIUS) | read | `update_networking.sh:415-416`, `static/configs/.tmp_update/config/dnsmasq.conf`, `hostapd.conf` |
| Latest: dnsmasq 2.93 (2026-06-04); hostapd 2.12.1 (2026-12-01) | read | `https://thekelleys.org.uk/dnsmasq/`, `git ls-remote`; `https://w1.fi/releases/` |
| dnsmasq CVEs after 2.89 in NVD: CVE-2023-28450 (EDNS size, fixed 2.90), CVE-2023-49441, CVE-2026-2291 (`extract_name` heap overflow), CVE-2026-5172, CVE-2026-4890/-4891 (DNSSEC), CVE-2026-4892 (DHCPv6), CVE-2026-4893, CVE-2026-6507 (BOOTREPLY), CVE-2026-12725, CVE-2026-12969, CVE-2026-93006…-93011, CVE-2026-133730 (DHCPv6 relay) | read | NVD keyword search `dnsmasq` (filtered to dnsmasq itself) |
| w1.fi advisories after hostapd 2.10: 2024-1 (RADIUS, CVE-2024-3596), 2024-2 (SAE H2E groups), 2026-1 (multi-link, v2.11+), 2026-5 (RADIUS Message-Authenticator) | read | `https://w1.fi/security/` |

**Reachability (inference).** None of hostapd's advisories applies to a WPA-PSK, RADIUS-free, SAE-free config. dnsmasq's DNS-parsing CVEs need a DNS reply from upstream, and `no-resolv` with no `server=` leaves it with no upstream; its DHCPv4 code is reachable by any hotspot client. **Build: dnsmasq easy (no dependencies); hostapd medium** (libnl and OpenSSL first).

### 4.8 wpa_supplicant and wpa_cli (`miyoo/app`, outside `.tmp_update`)

| Fact | Kind | Source |
|---|---|---|
| `static/build/miyoo/app/wpa_supplicant` is `wpa_supplicant v2.6`, built with `OpenWrt/Linaro GCC 6.4-2017.11`, linked to Stock's `libnl-tiny.so`; WPS strings present, no SAE or P2P strings | read | `strings`, `readelf` |
| Added in `176c80a1` (2023-03-01, "binaries / libs changes as in Shmurtz's demo SD") | read | `git log` |
| Onion starts it at Wi-Fi-on (`script/redirect/wpa_supplicant:6`); MainUI and the WPS script drive it through `wpa_cli` | read | that script; `research/wifi-and-libraries:docs/research/wifi-saved-networks.md:22-23,67` |
| Latest: 2.12.1 (2026-12-01) | read | `https://w1.fi/releases/` |
| Advisories reaching 2.6: 2017-1 KRACK (CVE-2017-13077, -13078, -13079, -13080, -13081, -13086, -13087, -13088), 2018-1 (CVE-2018-14526, "All wpa_supplicant versions"), 2026-2 ("All versions of wpa_supplicant"); 2019-x, 2022-1, 2024-2, 2026-3 need SAE; 2020-2, 2021-1 need P2P; 2026-4 needs mesh | read | `https://w1.fi/security/` and each advisory's text |

Whether the vendor patched KRACK into this 2.6 cannot be told from the binary (**unknown**). **Build: medium–hard (inference)**: the build itself is ordinary, but the result must keep working with Stock's `8188fu` driver over nl80211, MainUI's `wpa_cli` calls and `/appconfigs/wpa_supplicant.conf`, and it needs a device test.

### 4.9 iw and 4.10 libnl

`bin/iw` prints `iw version %s` with `5.9` stored nearby (**read**, `strings -n 2`); latest 6.17 (2025-09-03, kernel.org directory listing). `libnl-3.so.200`/`libnl-genl-3.so.200` carry no version string; latest libnl is 3.12.0 (2025-12-04, GitHub release). Both arrived in `d937d44f`; both are local netlink tools with no CVE found in NVD for this use. **Build: easy.** `iw` also links `libssl.so.3`/`libcrypto.so.3` (**read**, `readelf`), so it follows OpenSSL's SONAME.

### 4.11 ntpdate

| Fact | Kind | Source |
|---|---|---|
| `ntpdate 4.2.8p15@1.3728 Sat Apr 22 21:36:32 UTC 2023` | read | `strings` |
| Added in `087eedc6` (Upstream PR 853, 2023-06-01) because `ntpd` advanced time by an hour | claim | commit message |
| Latest 4.2.8p18 (2024-05-25); p16 fixed NTP bugs 3806–3808 and 3767, p17 and p18 "No security fixes" | read | `https://www.ntp.org/downloads/`, `https://www.ntp.org/support/securitynotice/` |
| NVD: CVE-2023-26551…-26554 are `mstolfp` out-of-bounds writes in libntp, "may be able to attack a client ntpq process"; CVE-2023-26555 is `praecis_parse` in a refclock driver | read | NVD |

Not reachable through `ntpdate` as far as the descriptions go (inference). **Build: easy** (but the NTP tree is large); BusyBox 1.38's `ntpd -q` is an alternative once #136 lands.

### 4.12 curl and 4.13 OpenSSL 3

| Fact | Kind | Source |
|---|---|---|
| `bin/curl` and `lib/libcurl.so.4` are `8.1.0-DEV`, built with Debian 8.3.0 cross GCC; commit message: "Freshly compiled curl 8.1.0-DEV (5fec927)… with support of freshly compiled openssl (864c70e)" | read; claim | `strings`; `b5595686` (2023-03-28) |
| `5fec927` is curl master of 2023-03-27; `864c70e` is OpenSSL master of 2023-03-27 | read | `gh api repos/curl/curl/commits/5fec927`, `gh api repos/openssl/openssl/commits/864c70e` |
| `libcrypto.so.3` says `OpenSSL 3.2.0-dev`; `libssl.so.3`'s newest symbol version is `OPENSSL_3.0.3`; `bin/openssl` (added `17dc7e98`, 2023-06-14) says `OpenSSL 3.1.0 14 Mar 2023` | read | `strings` |
| libcurl needs `libssl.so.3`, `libcrypto.so.3`, `libz.so.1` (resolved from `miyoo/lib`, zlib 1.2.8), no nghttp2, no libssh | read | `readelf -d`; `cmp miyoo/lib/libz.so.1 miyoo/lib/libz.so.1.2.8` |
| Users of OpenSSL 3: curl, hostapd, hostapd_cli, iw, `openssl` (scraper credential decoding, `scrap_screenscraper.sh:280-281`); users of libcurl: curl, poppler | read | `readelf -d` over `static/build` |
| Latest: curl 8.23.0 (2026-10-14); OpenSSL 4.1.1 (2026-12-01) | read | GitHub releases |
| curl's `vuln.json` lists 60 vulnerabilities whose affected versions include 8.0.1 or 8.1.0. Four were fixed in 8.1.0 (CVE-2023-28319…-28322, published 2023-05-17, so most likely after `5fec927`: inference); the rest include CVE-2023-38545 (SOCKS5 heap overflow, High), CVE-2023-38039 (headers eat memory), CVE-2023-38546, CVE-2023-46218, CVE-2024-2004, CVE-2024-7264, CVE-2024-11053, CVE-2025-0725 and the 2025–2026 batches | read | `https://curl.se/docs/vuln.json` |
| OpenSSL advisories since 2023-03-27 that list a 3.1.0 or 3.0.x range, e.g. CVE-2023-2650, CVE-2023-5363, CVE-2024-6119, CVE-2024-5535, CVE-2025-9230, CVE-2025-15467 (High, CMS stack overflow), CVE-2026-45447 (High, `PKCS7_verify` use-after-free), CVE-2026-84782 (High, DTLS); the 2026 advisories list fixes only for the 3.0, 3.4, 3.5, 3.6, 4.0 and 4.1 lines | read | `https://openssl-library.org/news/vulnerabilities/` |

**Reachability (inference).** curl is used for plain GETs to fixed hosts without a proxy, so SOCKS5, HTTP/2, SSH, LDAP, netrc and cookie issues do not apply; response-handling bugs (CVE-2023-38039) do, from any host or from anyone in the path, because `-k` disables verification. Most OpenSSL advisories are in CMS/PKCS7/CMP/DTLS code that a TLS client doing GET does not reach. The larger problem is the missing certificate check. **Build: medium**: OpenSSL `Configure linux-armv4` plus curl's autoconf; keep the SONAMEs `libssl.so.3`/`libcrypto.so.3`/`libcurl.so.4` so hostapd, iw and poppler keep loading; ship a CA bundle and set `CURL_CA_BUNDLE` or `--cacert`.

### 4.14 OpenSSL 1.1.0i

`lib/libcrypto.so.1.1` is `OpenSSL 1.1.0i 14 Aug 2018`, built with `OpenWrt/Linaro GCC 6.4-2017.11`, added in `176c80a1` (**read**). The only ELF files that need it are Parasyte's Python modules `_ssl.so` and `_hashlib.so`, which also need `libssl.so.1.1`, which is not on the card (**read**, `readelf -d`). So `_ssl` cannot load and only `_hashlib` might use it (**inference**). Recommendation: leave it to the Parasyte bundle or remove it after checking Parasyte's ports.

### 4.15 uclient-fetch (`wget`) and 4.16 mbedTLS

| Fact | Kind | Source |
|---|---|---|
| `bin/wget` is OpenWrt's `uclient-fetch` (strings `uclient-fetch`, `Usage: %s [options] <URL>`), needing `libuclient.so` and `libubox.so`; `libustream-ssl.so` (loaded by libuclient for HTTPS) needs mbedTLS | read | `strings`, `readelf -d` |
| `libustream-ssl.so` carries the build path `/home/alfchen/ProjectData/trimui_allwinner/s3_r333_tina_3.5.1/…/compile_dir/target/ustre…`; the mbedTLS libraries carry the same SDK's toolchain path and say `mbed TLS 2.2.1` | read | `strings` |
| So these are a Miyoo engineer's OpenWrt-based TrimUI (Allwinner Tina) SDK builds, not Stock firmware files and not built by Onion | inference from the paths | — |
| Added in `5088ed45` ("Adding wget with ssl support", 2023-03-27) | read | `git log` |
| Callers: OTA download, scrapers, `util_netcheck.sh`, always with `--no-check-certificate` or `http://` | read | section 4.0 |
| Latest Mbed TLS: 4.3.0 (2026-11-16); uclient/ustream-ssl/libubox are rolling OpenWrt git with no releases | read | GitHub releases |
| NVD: CVE-2019-5101/-5102 (ustream-ssl information leak), CVE-2020-7248 (libubox blob JSON stack overflow); for mbedTLS, 81 entries since 2016, including CVE-2018-0487 and CVE-2018-0488 (RCE, before 2.7.0/2.1.10), CVE-2017-18187, CVE-2017-14032, CVE-2017-2784 | read | NVD |

**Recommendation (inference).** Rebuilding this OpenWrt stack only to keep a second HTTPS client is poor value: curl already does the job. Move the `wget` callers to curl (Upstream PR 1958 does this for OTA), then delete `bin/wget` and the five libraries. ADR 0006 on `integration/busybox-1` keeps Onion's `wget` ahead of BusyBox's applet, so after deletion `wget` would resolve to BusyBox 1.38's applet; whether that build has HTTPS support was not checked.

### 4.17 jq

`bin/jq` says `1.6-dirty`; added in `c027a59c` (2023-04-04) with "credits Brocky / low_k0, https://github.com/Brocky/jq-miyoo-mini/" (**read**; the repo's latest release is `jq-1.6+miyoo-mini0.1.1`, 2022-07-22). Latest jq 1.8.2 (2026-06-20), with an official `jq-linux-armhf` asset (**read**, GitHub). NVD entries whose stated range includes 1.6: CVE-2024-23337 (≤ 1.7.1), CVE-2025-48060 (≤ 1.7.1, found by fuzzing), CVE-2026-32316 (≤ 1.8.1), CVE-2026-33947 (≤ 1.8.1), CVE-2026-39956 (< 1.8.2), CVE-2025-9403 (`jq_test.c`, ≤ 1.6, test code only); the decNumber ones (CVE-2023-50246, CVE-2023-50268, CVE-2024-53427) are 1.7+ only. jq parses JSON from `api.github.com`, `timeapi.io` and Screenscraper, all over `curl -k`. **Build: easy**, or use the official `jq-linux-armhf` asset after checking its glibc needs.

### 4.18 rsync

`bin/rsync` says `v3.2.7-17-g0698ea9a`, "no openssl-crypto", added `99a24024` (2023-03-28, "Credits: tuff") (**read**). No Onion script calls it (**read**, `grep -r rsync static/build/.tmp_update/script static/packages`), so it runs only when someone uses it over SSH. Latest 3.5.2 (2026-11-03). NVD: CVE-2024-12084…12088 and CVE-2024-12747 (Jan 2025), CVE-2025-10158, and the 2026 batches (CVE-2026-43617…43620, CVE-2026-53783…53803, CVE-2026-70452…70464, CVE-2026-119741). Client-side ones (malicious server) apply if the user syncs from an untrusted server. **Build: easy.**

### 4.19 7-Zip

`bin/7z` says `7-Zip (z) 22.01 (armt) : Copyright (c) 1999-2022 Igor Pavlov : 2022-07-15`, built with Arm GNU 9.2-2019.12, dynamic (`GLIBC_2.16`, `libstdc++.so.6`) (**read**). The installer copies it into its own `bin/` (`Makefile:155`). Latest 26.06 (2026-11-07), with an official `7z2606-linux-arm.tar.xz` (**read**). NVD: CVE-2023-31102 (Ppmd7, < 23.00), CVE-2023-40481 (SquashFS write), CVE-2023-52168/-52169 (NTFS, < 24.01), CVE-2024-11477 (Zstd, < 24.07), CVE-2025-53816/-53817 (< 25.00), CVE-2025-55188 (symlinks, < 25.01), CVE-2025-11001/-11002 (ZIP traversal), CVE-2026-14266 (XZ heap overflow), CVE-2026-48092…48112, CVE-2026-104086, CVE-2026-125742. Inputs: OTA zips and themes, downloaded without certificate checks. **Build: easy** (official binary; check it needs no newer `GLIBCXX` than 3.4.25).

### 4.20–4.21 SQLite

`bin/sqlite3` is 3.41.2 (`2023-03-22 11:56:21 0d1fc92f…`), added `5cbe5052` (2023-10-17) (**read**). `lib/libsqlite3.so*` is 3.39.0, covered in `research/wifi-and-libraries:docs/research/sdl-sqlite-on-the-card.md` §1. Latest 3.54.1 (2026-10-16) (**read**, `https://www.sqlite.org/chronology.html`). sqlite.org's CVE page lists, among others, CVE-2025-7458 (fixed 3.42.0), CVE-2025-29087 (3.49.1), CVE-2025-6965 (3.50.2), CVE-2025-7709 (3.50.3) and ten 2026 CVEs fixed in 3.54.0; all need attacker-controlled SQL or database files. Local only. **Build: easy** (amalgamation).

### 4.22 FFmpeg (screen recorder) and x264

`bin/ffmpeg` says `FFmpeg version N-110759-gd815584755` (a 2023 git build), needs `libx264.so.155` (x264 core 155) (**read**). Added `d414814d` (Upstream PR 1299, 2023-12-14) for Tweaks' screen recorder (**read**). Input is the framebuffer, not network or user files (**inference**). Latest FFmpeg 9.1 (tag `n9.1`). **Build: medium.** Low priority.

### 4.23 ffplay and FFmpeg 2.4.14

`bin/ffplay` and `ffplay_16_9` say `version 2.4.14` and need FFmpeg 2.4 libraries (`libavcodec.so.56` …) that exist only in `lib/parasyte` (`FFmpeg version 2.4.14`) (**read**). Used by the "Video Player (FFplay)" app and MAME 2003-Plus launcher (**read**, `static/packages`). FFmpeg's security page lists 2.4.14 as the last 2.4 release (fixing CVE-2016-10191, CVE-2016-10192, CVE-2016-6164 and others); every later FFmpeg fix is missing (**read**, `https://ffmpeg.org/security.html`). Input: video files on the card. **Build: medium** (it would also need its own libraries instead of Parasyte's). Low priority.

### 4.24 LibVNCServer and framebuffer-vncserver

`lib/libvncserver.so.1` says `LibVNCServer 0.9.14`; `bin/vncserver` is built from `/root/workspace/framebuffer-vncserver/src/framebuffer-vncserver.c` ("default is 5900") (**read**). Started from Tweaks as `vncserver -k /dev/input/event0 -F <fps> -r 180` (`src/tweaks/network.h:385`), so a VNC client gets the screen and can inject input (**read**; inference for "inject"). Added `24792bfe` (Upstream PR 1206, 2023-12-14). Latest 0.9.15 (2024-12-22); NVD lists CVE-2026-32853/-32854 for "0.9.15 and prior", and CVE-2020-25708 for 0.9.12 (**read**). Upstream framebuffer-vncserver has no tags. **Build: easy** (CMake). The lack of authentication is the exposure; it is documented by Onion as intended.

### 4.25 dosfstools `fsck.fat`

`fsck.fat 4.2+git (2021-01-31)`, added `14e1c487` (2023-06-15) for the OTA disk check (**read**). Latest release is still 4.2 (2021-01-31) (**read**). Nothing to do.

### 4.26 Parasyte runtime

| Fact | Kind | Source |
|---|---|---|
| `lib/parasyte/` holds 77 entries: a glibc 2.28 copy (`libc.so.6`, "GNU C Library (GNU Toolchain for the A-profile Architecture 8.2-2018-08) … 2.28", plus `ld-linux-armhf.so.3`, `libm`, `libpthread`, `libdl`), Python 2.7.18 (`libpython2.7.so.1.0`, `python2.7/`), FFmpeg 2.4.14 libraries, `libcurl.so.4` 7.79.1, Mesa/EGL/GLES, X11/xcb, glib/gio, cairo, pixman, fontconfig, `libpng16`, `libjpeg.so.9`, `libtiff.so.5`, `libwebp.so.7`, `libx264.so.152`, SDL 1.2 and SDL2 | read | `ls`, `strings` |
| `bin/parasyte/python*` are 5 KB launchers | read | `ls -la` |
| Added in `7e2fab58` ("V4.1 beta with ports", 2023-03-13) | read | `git log` |
| `runtime.sh:4` (and `blue_light.sh:3`, `disp_csc_reset.sh:4`, `init_env.sh:3`) put `$sysdir/lib/parasyte` last in the global `LD_LIBRARY_PATH` | read | those lines |
| So any program whose library is not found earlier loads Parasyte's copy: poppler (`green`) gets `libpng16`, `libjpeg.so.9`, `libtiff.so.5` from there | read (`readelf -d` of `libpoppler.so.94`) + inference (resolution order) | — |
| Python 2.7 support "officially stopped January 1 2020"; 2.7.18 is the last release | read | `https://peps.python.org/pep-0373/` |

This is a third-party ports runtime, not something Onion maintains; updating it is out of Onion's hands (**inference**). The actionable item is the global `LD_LIBRARY_PATH` entry: scoping it to the programs that need it would stop Parasyte's 2016–2021 libraries from being picked up by unrelated programs. Which ports and programs depend on that global entry was not checked (open question).

### 4.27–4.32 PDF stack, SDL_gfx

| Fact | Kind | Source |
|---|---|---|
| `bin/green/green` says "green - the PDF reader" and needs `libpoppler-glib.so.8`, glib, cairo, SDL 1.2 | read | `strings`, `readelf -d` |
| `libpoppler.so.94` says `0.84.0`; `libopenjp2.so.2.4.0` and `liblcms2.so.2.0.12` by file name (OpenJPEG 2.4.0, lcms 2.12) | read | `strings`, `ls` |
| `libjbig2dec.so*` and `libgumbo.so*` are needed by no ELF file in `static/build` and no file in `static/packages` mentions them | read | `readelf -d` scan; `grep -rl -a libgumbo.so static` |
| Latest: poppler 26.12.0, OpenJPEG 2.5.4 (2025-09-20), lcms2 2.20 (2026-10-31), jbig2dec 0.20 (2023-09-14), gumbo 0.10.1 (2015, Google's last), SDL_gfx 2.0.28 | read | `git ls-remote` (poppler, SDL_gfx), GitHub releases |
| `lib/libSDL_gfx.so.15` is SDL_gfx 2.0.x (`SDL_gfxBlitRGBA`), used by `imgpop` and GMU; root `lib/libSDL_rotozoom.so` is built from `SDL_rotozoom.c` and used by many of Onion's own programs | read | `strings`, `readelf -d`, `src/*/Makefile` |

All local-file parsers with no network input (**inference**). Poppler is "hard" to rebuild because current poppler is a C++ project with a large dependency tree (cairo, glib, fontconfig, freetype, OpenJPEG, lcms, libtiff, libjpeg, libpng, curl) and its C++ must fit `GLIBCXX_3.4.25` or be linked statically (**inference**; poppler's compiler requirement was not checked). jbig2dec and gumbo can be deleted.

### 4.33 AdvanceMAME / AdvanceMENU and 4.34 ScummVM

`bin/adv/advmame` says "AdvanceMAME - Copyright (C) 1999-2018 by Andrea Mazzoleni", built with Debian 8.3.0 cross GCC; the exact version is not in the binary (**read**). Latest v5.0 (2025-05-14). `bin/scummvm` says `ScummVM 2.7.0git (Oct 24 2022 20:37:46)` (**read**); latest v2026.4.0 (2026-10-11). Both are emulators reading local game files; no CVEs were looked up. Not recommended for updating on security grounds.

### 4.35 st (Terminal)

Built from the submodule `third-party/Terminal` = `OnionUI/app-Terminal` at `b8d6f98` (2023-09-03), a fork of `Shourai/st`, itself "st - simple terminal … Modified to run on RS-97" (**read**, `.gitmodules`, `git submodule status`, `gh api repos/OnionUI/app-Terminal`). `Makefile:194-195` copies `st` into `.tmp_update/bin`. Onion-maintained fork; nothing upstream to follow.

### 4.36 `libcrypt.so.1` and `libutil.so.1`

Both are glibc libraries built with `OpenWrt/Linaro GCC 6.4-2017.11` (same TrimUI SDK toolchain as #15), added in `176c80a1` (**read**). `/lib` comes first in `LD_LIBRARY_PATH`, so the device's own `libcrypt-2.28.so` wins over the shipped `libcrypt.so.1`; Stock has no `libutil`, so Dropbear and Parasyte's Python load the shipped `libutil.so.1`, which carries `GLIBC_PRIVATE` references from a different glibc build (**read** for the facts; **inference** for the resolution). That it works today is shown by SSH working; replacing it with glibc 2.28's own `libutil` (from the Debian 10 image) removes the mismatch at no cost (**inference**).

## 5. Ranking

Exposure was scored from section 4.0: automatic network use (curl/OTA, wpa_supplicant) > opt-in LAN listener as root without auth by default (File Browser, Dropbear, bftpd, Samba, VNC, Telnet) > hotspot-only (dnsmasq, hostapd) > network data parsed by a local tool (jq, 7-Zip) > local files only. Staleness is years behind plus the count and severity of applicable CVEs. Effort is the "Build" column. The ranking in the summary follows; the reasoning behind the less obvious places:

- **File Browser above Dropbear**: both are root listeners, but File Browser's no-auth mode needs no password at all, it has many more applicable advisories, and its update is a download.
- **The TLS path ranks third, not first**, although it is the only automatic one, because its CVEs are mostly unreachable for plain GETs; its value is in fixing the configuration (CA bundle, no `-k`, no `curl | sh`), which is cheap once the library update is done.
- **wpa_supplicant fifth**: highest exposure by default (adjacent attacker, always on with Wi-Fi), but medium–hard effort and a device test that must cover MainUI's Wi-Fi screens and WPS.
- **Samba sixth**: real, reachable CVEs, but opt-in and the hardest build in the list.
- **VNC tenth**: a library update does not change that it has no authentication.
- **Telnet** is Stock BusyBox's `telnetd` and is not in the ranking: it is replaced by #136 (below), not updated separately.

## 6. Not third-party, or not Onion's: listed for completeness

**Onion's own programs** (built from `src/` by `Makefile:118-144,166-167` into `.tmp_update/bin`): `bootScreen`, `chargingState`, `gameSwitcher`, `mainUiBatPerc`, `keymon`, `playActivity`, `themeSwitcher`, `tweaks`, `packageManager`, `sendkeys`, `setState`, `renameRom`, `infoPanel`, `prompt`, `batmon`, `easter`, `read_uuid`, `detectKey`, `axp`, `pressMenu2Kill`, `pngScale`, `libgamename.so`, `gameNameList`, `sendUDP`, `tree`, `pippi`, `cpuclock`, `clock`, `randomGamePicker` (**read**). Prebuilt in `static/build/.tmp_update/bin` but Onion's or its contributors' code: `jpg2png` (source in `src/jpg2png`, not in the `Makefile`), `jpg2png_stb` (embeds `stb_image.h`/`stb_image_resize.h`), `readline` (embeds `linenoise.c`), `xcrc`, `imgpop`, `disp_init`, `freemma` (**read**: strings, file names in the binaries, `git log`). Root `lib/libkbinput.so` (Upstream PR 1253, XK) and `lib/libgfx.so` (a C++ `GFX_*` wrapper over `MI_GFX`, origin not named in the binary) are in this group too; their source is not in this repository (**read**). Scripts and data: `shutdown`, `mainui_off_order`, `adv/advexec.sh`, `adv/run_advmenu.sh`.

**Stock's or Miyoo's own files that Onion copies**: `MainUI-283-clean/expert`, `MainUI-354-clean/expert` (Stock MainUI, patched; Arm GNU 8.2-2018-08, `GLIBC_2.28`), root `lib/libshmvar.so` (same toolchain), root `lib/libpng.so` (`libpng version 1.2.56`, build paths under `/home/alfchen/ProjectData/miyoo_sigmastar/ssd202/`), and the SDL 1.2 family, `audioserver` and `libpadsp.so` in `miyoo/` (covered by `research/wifi-and-libraries:docs/research/sdl-sqlite-on-the-card.md` and `research/audioserver:docs/research/audioserver.md`). The Miyoo engineer's OpenWrt/TrimUI builds (#8, #14, #15, #16, #37) are vendor builds, but not files of this device's Stock firmware: the scan shows Stock carries OpenSSL 1.0.0 in `/config/lib` and no `wpa_supplicant` binary in `/customer/app` (**read**, `2-firmware-libs.txt`, `1-system.txt`).

**Stock firmware tools Onion runs but does not ship**: BusyBox 1.20.2 applets, among them `telnetd` (Onion's Telnet service, `update_networking.sh:336`), `udhcpc`, `ping`, `nslookup`. Stock starts `telnetd -l sh` on its own; Onion kills it at its first networking check (`update_networking.sh:317-323`), so an unauthenticated root shell on port 23 exists from Stock's start-up until then if Wi-Fi is already up (**read** for the code and comment; **inference** for the window).

**Pending: BusyBox 1.38.0.** Branch `integration/busybox-1` (PR #136, "Build our own BusyBox 1.38.0 for the Cortex-A7, measured on the device", open on 2026-12-04) ships `.tmp_update/bin/busybox` built from source and links its applets into `/tmp/applets`, first in `PATH`, with names already in `.tmp_update/bin` winning (ADR 0006 on that branch). Its configuration keeps `tcpsvd`, `ftpd` and `telnetd`. Once it lands, Onion's `telnetd` would resolve to 1.38.0's applet when started from `runtime.sh`'s `PATH` (**inference** from ADR 0006). It is not in the ranking because it is already in progress.

## 7. Open questions and unknowns

- **Exact versions not determined**: libnl (3.x), SDL_gfx (2.0.x), AdvanceMAME, green, jbig2dec, gumbo, the OpenWrt uclient/libubox/ustream snapshot, the glibc version of the shipped `libcrypt.so.1`/`libutil.so.1`, OpenSSH `sftp-server` (bounded to 8.0–8.4).
- **Whether the vendor's wpa_supplicant 2.6 has the KRACK and CVE-2018-14526 backports.** The binary has no patch level; only a protocol test would tell.
- **The `-MM` Dropbear changes.** The source repository is gone. What exactly differs from stock 2022.83 (besides the compiled-in paths and environment) is unknown; a rebuild should be compared with the old binary's behaviour on the device (blank-password root with `-B`, `onion` with `-R`, SFTP).
- **File Browser database compatibility** from 2.26.0 to 2.63.x, and whether the `config set` flags Onion uses still exist. Not tested.
- **Who depends on `lib/parasyte` being on the global `LD_LIBRARY_PATH`.** poppler does (for `libpng16`, `libjpeg.so.9`, `libtiff.so.5`); the ports and other apps were not traced.
- **CVE-2026-1933 (Samba reparse points) and CVE-2026-120377** were not assessed against Onion's `smb.conf`; the latter's announcement page did not load.
- **Whether BusyBox 1.38's `wget` applet in #136 supports HTTPS**, which decides whether deleting uclient-fetch needs every caller moved to curl first.
- **Out of scope but networked**: `runtime.sh:450` writes `network_cmd_enable = "true"` into RetroArch's config, which makes RetroArch listen for network commands (UDP 55355 by RetroArch's default, not checked here) whenever it runs.
