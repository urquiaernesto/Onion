# What the driver's Miyoo Mini Plus holds

Read from the device over ssh on 2026-12-01, with Onion 4.4.0.1 (the fork's `main`) freshly installed on a new 64 GB card. Every command only read; the raw output is in `device-scan-2026-12-01/`. `/appconfigs` (wifi credentials) was not read.

## Processor and memory

| Fact | Value | Raw file |
| --- | --- | --- |
| Model | 354, Miyoo Mini Plus | `/tmp/deviceModel` |
| SoC | `SStar Soc (Flattened Device Tree)` | `0-cpu-busybox.txt` |
| Cores | 2, `CPU implementer 0x41`, `CPU part 0xc07` (Arm Cortex-A7), revision 5 | `0-cpu-busybox.txt` |
| Features | `neon vfpv4 vfpd32 idiva idivt thumb thumbee lpae` | `0-cpu-busybox.txt` |
| cpufreq | 400, 600, 800, 1000, 1100, 1200 MHz; governor `ondemand` | `0-cpu-busybox.txt` |
| Memory | `MemTotal` 103360 kB; the kernel command line gives Linux 127 MB (`LX_MEM=0x7f00000`) and keeps 21 MB for the vendor's media heap (`mma_heap ... sz=0x1500000`) | `1-system.txt` |
| Swap | `/mnt/SDCARD/cachefile`, 131064 kB | `1-system.txt` |

## Firmware (internal flash, read-only)

The internal flash is about 16 MB in eight partitions. Everything Miyoo ships is squashfs, mounted read-only and full; only `appconfigs` (832 kB, jffs2) is writable.

| Partition | Size | Mounted at | Holds |
| --- | --- | --- | --- |
| `BOOT` | 384 kB | | bootloader |
| `KERNEL` | 2 MB | | Linux 4.9.84, built 2023-06-28 with GCC 8.2.1 |
| `KEY_CUST`, `LOGO` | 64 kB, 128 kB | | |
| `rootfs` | 1.8 MB | `/` | BusyBox 1.20.2 (built 2019-06-02, 937176 bytes), glibc 2.28, `libstdc++.so.6.0.25`, `libgcc_s` |
| `miservice` | 3.5 MB | `/config` | the vendor's `libmi_*.so` (display, 2D scaler, audio, wifi), OpenSSL 1.0.0 |
| `customer` | 7.4 MB | `/customer` | Miyoo's `MainUI`, `keymon`, `audioserver`, SDL 1.2 and its image/mixer/ttf libraries, freetype, libpng 1.2, zlib 1.2.8 |
| `appconfigs` | 832 kB | `/appconfigs` | settings, wifi configuration |

- Firmware version: `miyoo_version=202306282128`; the upgrade image it accepts is `miyoo354_fw.img`.
- Kernel modules loaded: the vendor's `mi_*` set and `mhal` (proprietary, marked `P`), `fbdev`, and the wifi driver `8188fu`, which is loaded from the SD card.
- BusyBox applets include `sha256sum`, `sha1sum`, `md5sum`, `base64`, `timeout`, `wget`, `unzip`, `tar`, `awk`, `sed`. The full list is in `0-cpu-busybox.txt`.

## What Onion puts over the firmware

Onion never writes the internal flash. At boot it bind-mounts files from the SD card over the firmware's:

- `/mnt/SDCARD/miyoo/app/MainUI` (Onion's copy of the menu binary),
- `/customer/lib/libgamename.so`,
- `/mnt/SDCARD/RetroArch/retroarch` (the Mini Plus build),
- `/etc/passwd` and `/etc/group`.

## The SD card

| Folder | Size |
| --- | --- |
| `.tmp_update` (Onion's programs, scripts, libraries) | 334 MB |
| `RetroArch` (271 cores) | 404 MB |
| `App` | 305 MB |
| `BIOS` | 92 MB |
| `Themes` | 71 MB |
| `miyoo` | 38 MB |
| `Media`, `Icons` | 13 MB, 5 MB |

Libraries Onion carries on the card (`.tmp_update/lib`, `miyoo/lib`): SDL 1.2 and friends, libcurl, libcrypto/libssl (OpenSSL 3), mbedTLS with `libuclient`/`libustream-ssl` (used by `wget`), sqlite3, libpng, freetype, poppler, x264, libvncserver, libnl. The file list with sizes is in `3-sd.txt`.

Tool versions on the card: RetroArch 1.22.2 (GCC 8.3.0), curl 8.1.0-DEV with OpenSSL 3.2.0, Dropbear 2022.83, sqlite 3.41.2, rsync 3.2.7, jq 1.6, 7-Zip 22.01, ffmpeg N-110759 (2023).
