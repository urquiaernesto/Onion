# Observable surface of `pippi`

Written from `src/pippi/pippi.c` and `src/common/utils/hash.h` as the Fork adopted them (tag `port-base`), before porting. Every item names the cases in `cases/` that cover it, or is marked **unverified** with the reason.

No script in `static/` or `src/` calls `pippi`. It is installed in `.tmp_update/bin`, which is on `PATH` in the Terminal app and in a remote shell, so its callers are people and whatever they script. What it prints for the path of a rom is the number the Game Switcher names that game's files with: the same hash, which the Game Switcher computes for itself.

## Arguments and options

| Item | Cases |
| --- | --- |
| It takes none: whatever it is given is ignored | `arguments-are-ignored` |

## Files read and written

| Item | Cases |
| --- | --- |
| Reads stdin to its end, whatever its size and however it arrives: a pipe, a file, in pieces | `large-input`, `large-input-of-odd-length`, `input-from-a-file`, `input-in-pieces` |
| Nothing on stdin is the empty text | `empty-input` |
| Every byte counts as it comes, a newline too, and bytes need not be UTF-8 | `newline-counts`, `bytes-that-are-not-text` |
| The text ends at its first NUL byte; what follows is read and not hashed | `stops-at-nul` |
| A read that fails ends the input like its end does | `stdin-that-cannot-be-read` |
| Writes no file | `writes-no-file` |
| stdin closed: the empty text, exit 0 | **unverified**: under qemu a closed stdin is not closed for the program. The emulator opens the binary first and gets descriptor 0 for it, so the C and the Port both hash the first bytes of their own file. Run by hand on the device, the C prints `1493889190`, the hash of the empty text. The Port reads nothing there either: Rust opens `/dev/null` on a standard descriptor it finds closed. The manual session runs it. |
| stdin a terminal: reads until Ctrl-D | **unverified**: the checks have no terminal. The manual session types into one. |

## The hash

| Item | Cases |
| --- | --- |
| A text of up to eight bytes is hashed as one word | `short-text`, `newline-counts` |
| The empty text is hashed as a word of zeros, whatever follows its NUL | `empty-input`, `stops-at-nul` |
| A longer text is hashed in pairs of words, one from each end | `longer-text`, `large-input`, `bytes-that-are-not-text` |
| A longer text whose length is not a multiple of four is hashed the same way | `lengths-that-are-not-a-multiple-of-four`, `large-input-of-odd-length`, `rom-paths` |
| The path of a rom, as a script would ask for it | `rom-paths`, `input-from-a-file` |

## Standard output and standard error

| Item | Cases |
| --- | --- |
| One line on stdout: the hash as an unsigned decimal number | every case |
| Its output reaches a pipe or a file when the program ends | `piped-into-head` |
| A write to stdout that fails is not an error | `stdout-that-cannot-be-written`, `closed-stdout` |
| Nothing on stderr in a run that works, so a stderr that cannot be written changes nothing | `stderr-that-cannot-be-written` |
| `Memory allocation error` or `Memory reallocation error` on stderr when there is no memory for the input | **unverified**: running out of memory cannot be provoked in a way that repeats, and stderr is log, which the checks never compare. The Port asks for its buffer the same way, 1024 bytes that double, and writes the same two texts when it is refused. |

## Screens

None.

## Signals

| Item | Cases |
| --- | --- |
| `SIGPIPE` kills it when it writes to a pipe nobody reads | `closed-pipe` |
| It handles no signal: every other one keeps its default action | **unverified**: a kill while it reads leaves no output to compare. The C installs no handler. The Port installs one, for `SIGPIPE` alone: the shared entry point uses it to give that signal back the default action Rust takes away. For every other signal neither does anything. |

## Exit codes

| Item | Cases |
| --- | --- |
| 0 after printing the hash, also when stdin could not be read or stdout could not be written | every case but `closed-pipe` |
| 1 when there is no memory for the input | **unverified**: see the two messages above. |
| Killed by `SIGPIPE` (141 to a shell) | `closed-pipe` |

## Where the captures come from

From the C under qemu, as for every Port, except three cases: `lengths-that-are-not-a-multiple-of-four`, `large-input-of-odd-length` and `rom-paths`. Each says so in its first lines.

Past eight bytes, a text whose length is not a multiple of four makes the C read a 64-bit word from an address that is not a multiple of four. The processor refuses that read. On the device the kernel then does the read for the program (`/proc/cpu/alignment` counts them, under `DWord`), and the C prints its hash. qemu has no such kernel: it kills the C with `SIGBUS`. On a machine that emulates the image the emulator then hangs instead of dying, which is how a capture of these cases stops forever on the development Mac.

So the captures of those three cases were taken from the C on the Miyoo Mini Plus, on 2026-11-30: Onion `v4.4.0-beta-20260120-07505ea5`, the Base, whose `/mnt/SDCARD/.tmp_update/bin/pippi` has the MD5 `a8411048ef204ccd0af8313d269e0f8d`. The case ran on the development machine, and `on-device.sh` ran the device's `pippi` for it over ssh. Texts that both can hash come out the same from the C under qemu and from the C on the device.

The Port reads its words byte by byte and is refused nothing, so its checks run all the cases under qemu.

To take the captures again, never run `tools/parity.sh capture pippi` on the whole folder. Take the two sets apart and put them together:

```sh
# Every case but the three, from the C under qemu.
mkdir -p target/qemu/pippi/parity target/device/pippi/parity/cases
cp -R ports/pippi/parity/cases target/qemu/pippi/parity/
grep -l "Captured on the device" target/qemu/pippi/parity/cases/*.sh | xargs rm
git archive port-base src/pippi src/common include lib > target/c.tar
.github/scripts/in-toolchain.sh --cross /bin/bash -c \
  'mkdir /tmp/c && tar -x -C /tmp/c -f target/c.tar &&
   make -C /tmp/c/src/pippi BUILD_DIR=/tmp &&
   PARITY_PORTS=$PWD/target/qemu tools/parity.sh capture pippi /tmp/pippi'

# The three, from a device that has the C installed: an Onion at the Base,
# not a build of the Fork that already carries the Port.
cp $(grep -l "Captured on the device" ports/pippi/parity/cases/*.sh) target/device/pippi/parity/cases/
PARITY_DEVICE=root@<address> PARITY_PORTS=$PWD/target/device \
  PARITY_RUNNER=$PWD/ports/pippi/parity/on-device.sh tools/parity.sh capture pippi /bin/sh

cp target/qemu/pippi/parity/reference/* target/device/pippi/parity/reference/* ports/pippi/parity/reference/
```
