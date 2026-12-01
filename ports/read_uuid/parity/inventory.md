# Observable surface of `read_uuid`

Written from `src/read_uuid/read_uuid.c` as the Fork adopted it (tag `port-base`), before porting. Every item names the cases in `cases/` that cover it, or is marked **unverified** with the reason.

Two scripts call it, both inside `$( )`, which drops the newline at the end of what it prints. `runtime.sh` runs it at boot, writes what it prints to `/tmp/deviceSN`, and names the device's settings file after it, `.tmp_update/config/system/<serial>.json`. `shutdown` moves `system.json` to that same file name.

Every case sources `device.sh`, which stands in for `/config/riu_r`, the device's tool that prints a register of the chip.

## Arguments and options

| Item | Cases |
| --- | --- |
| It takes none: whatever it is given is ignored | `arguments-are-ignored` |

## Commands run and files read and written

| Item | Cases |
| --- | --- |
| Runs `/config/riu_r 20 <register> \| awk 'NR==2'` through `/bin/sh -c` for registers 18, 17 and 16, in that order, each once, and waits for each | `calls-riu_r`, `serial` |
| Of what a command prints, it keeps what `awk` leaves: the second line of `riu_r` | `only-the-second-line` |
| The serial number is the three values one after the other, with every `0x` and every newline removed, wherever they are; nothing else is changed | `serial`, `0x-anywhere`, `values-as-they-are` |
| An empty second line counts as an empty value; three of them print an empty line | `values-as-they-are` |
| A command's output is read in pieces of 254 bytes and only the last piece is kept | `long-line` |
| A command that prints nothing, because `riu_r` prints fewer than two lines, prints nothing or is not there: `Error executing command: <command>` on stderr, nothing on stdout, exit 1, and the registers after it are not read | `register-with-one-line`, `register-with-no-output`, `no-riu_r` |
| The exit status of a command does not matter, only what it prints | `status-of-riu_r-is-ignored` |
| The commands get the program's stdin and stderr | `riu_r-reads-stdin` |
| Writes no file | `writes-no-file` |
| A value ends at its first NUL byte | **unverified**: `awk` stands between `riu_r` and the program, and the image's `mawk` ends a line at a NUL itself, so no NUL reaches the program under qemu. The Port cuts at the NUL as the C's `strdup` does, and a unit test of `read_uuid.rs` covers it. |
| Three values longer than 21 bytes together, newlines included | An Intended difference: see `intended-differences.md`. No case: the C overflows its buffer there. |
| The shell cannot be started: `Error executing command: <command>`, exit 1 | **unverified**: the checks need `/bin/sh` themselves, and running out of processes cannot be provoked in a way that repeats. The Port writes the same text and exits with the same status. |
| What the device's `riu_r` prints for those three registers | **unverified** on the development machine: `device.sh` prints the value on the second line, as the C expects. The manual session compares the Port with `riu_r` on the device. |

## Standard output and standard error

| Item | Cases |
| --- | --- |
| One line on stdout: the serial number | `serial`, `as-scripts-call-it` |
| Its output reaches a pipe or a file when the program ends | `as-scripts-call-it` |
| A write to stdout that fails is not an error | `closed-stdout`, `stdout-that-cannot-be-written` |
| A write to stderr that fails is not an error | `stderr-that-cannot-be-written` |
| What is written on stderr | **unverified**: stderr is log, and the checks never compare it. The Port writes the C's text, and each case that provokes it checks what goes with it: the status and an empty stdout. |

## Screens

None.

## Signals

| Item | Cases |
| --- | --- |
| `SIGPIPE` kills it when it writes to a pipe nobody reads | `closed-pipe` |
| It handles no signal: every other one keeps its default action, also while it waits for a command | **unverified**: the program ends as soon as the three commands do, and a kill while one runs leaves no output to compare. The C installs no handler. The Port installs one, for `SIGPIPE` alone: the shared entry point uses it to give that signal back the default action Rust takes away. |
| The signals the commands start with | An Intended difference: see `intended-differences.md`. |

## Exit codes

| Item | Cases |
| --- | --- |
| 0 with a serial number printed | `serial` and every case that prints one |
| 1 when a command prints nothing | `register-with-one-line`, `register-with-no-output`, `no-riu_r` |
| Killed by `SIGPIPE` (141 to a shell) | `closed-pipe` |
