# Observable surface of `axp`

Written from `src/axp/axp.c` and `src/common/system/axp.h` as the Fork adopted them (tag `port-base`), before porting. Every item names the cases in `cases/` that cover it, or is marked **unverified** with the reason.

No script in `static/` or `src/` calls `axp`. It is installed in `.tmp_update/bin`, which is on `PATH` in the Terminal app and in a remote shell, so its callers are people and whatever they script, the way `readme_axp.txt` shows.

The cases fake what is around the program from outside it (`fakes.sh`): the bus's path, `/dev/i2c-1`, holds nothing, a file or a directory. None of them can be an I2C bus with a chip on it, so under qemu every read and write of a register fails, as it does on a device whose chip does not answer. What the program does with a register it could read or write is shown only on the device, never by the checks: writing to the power chip from a test can break the device. Those items are **unverified** and on the manual-session checklist.

## Arguments and options

| Item | Cases |
| --- | --- |
| No arguments: the usage, then every register from `00` to `FF`, 16 to a line after the number of the first in hex, and status 0 | `no-arguments` |
| A register that cannot be read shows as `--` | `no-arguments`, `no-arguments-bus-a-file`, `no-arguments-bus-a-directory` |
| A register that can be read shows as two hex digits in capitals | **unverified**: only the device has the chip. The manual session reads them. |
| The usage names the program as it was run, `argv[0]` | `no-arguments` shows it ends in `/axp`: under qemu `argv[0]` is the binary's path, which is not the same for the C and the Port, so the cases leave the folder out. The manual session runs it as `axp`. |
| With no `argv[0]` at all the usage says `(null)` | **unverified**: the harness cannot start a program without one. The Port prints `(null)` there too. |
| One argument reads that register. A read that fails prints nothing on stdout and ends with status 1 | `read`, `as-the-readme-calls-it` |
| A read that works prints `Read /dev/i2c-1-34 reg <register>, read value:<value>`, both in lower-case hex without leading zeros, and ends with status 0 | **unverified**: only the device has the chip. The manual session reads registers. |
| Two arguments write the second to the register the first names. A write that fails prints nothing on stdout and ends with status 1 | `write`, `as-the-readme-calls-it` |
| A write that works prints `Write /dev/i2c-1-34 reg <register>, write value:<value>` and ends with status 0 | **unverified**: only the device has the chip. The manual session writes a register the value it already holds. |
| A value that starts with `+` is or-ed into what the register holds: the register is read, `Bit ` is printed, and the result is written. Here the write fails: `Bit ` alone, status 1 | `set-bits`, `as-the-readme-calls-it` |
| With `+`, a read that fails counts as `-1`: every bit is set, `ff` is written and `ffffffff` printed | **unverified**: only the device has the chip, and the checklist must not set every bit of a power register. The Port does the same: see `ports/axp/src/axp.rs`. |
| Registers and values are read as `sscanf` reads `%x`: blanks, a sign, `0x`, hex digits up to the first byte that is none. Past 32 bits is `ffffffff`, a negative number wraps around | `registers-in-every-form`, `values-in-every-form` show what of it reaches stdout and the status: `Bit ` follows the first byte of the value alone, not what it reads as. Which register and which value reach the chip is **unverified** under qemu. The shared `sscanf_hex` has unit tests for each form, from the rules of glibc. |
| A register past a byte: the chip gets its low byte, and a read that works prints it whole | **unverified**: only the device has the chip. |
| A value past a byte, or negative: `Error on written value <value>` on stderr, the low byte is written all the same and the value printed whole | `values-in-every-form` shows the status. stderr is log, which the checks never compare. The chip is **unverified**. |
| An argument with no hex digits | `register-that-is-not-hex`, `values-in-every-form` show stdout and the status. What reaches the chip differs: see the Intended differences. |
| Arguments past the second are ignored | `more-arguments` |
| The arguments are bytes and need not be UTF-8 | `arguments-that-are-not-utf8` |
| It has no options: what looks like one is a number, or none | `registers-in-every-form` (`-1`, `+21`) |

## Files read and written

| Item | Cases |
| --- | --- |
| Opens `/dev/i2c-1` for reading and writing once for every access to a register, and closes it after: it does not create, empty or write to it as a file | `no-arguments-bus-a-file`, `write`, `set-bits`, `writes-no-file` |
| A bus that does not open, or that is no I2C bus, fails each access the same way | `no-arguments`, `no-arguments-bus-a-file`, `no-arguments-bus-a-directory`, `read` |
| Before each access it sets the bus's timeout to 50 ms and its retries to 1, and does not look at what the bus says to that | **unverified**: nothing a case can see changes when a bus refuses them, and only a real bus takes them. The Port makes the same two calls through the shared `i2c.rs`. |
| A read is one transfer of two messages to the chip at `0x34`: the register's number, then one byte read. A write is one transfer of one message: the register's number and the value | **unverified** under qemu, which has no I2C bus. The shared `system/axp.rs` has unit tests against a faked chip. The manual session reads and writes the real one. |
| The errno the C reports on stderr: the transfer's, or `Bad file descriptor` when the bus did not open | **unverified**: stderr is log, which the checks never compare. The shared module has unit tests for both. |
| Reads no other file and writes none; stdin is left alone | `writes-no-file` |

## Standard output and standard error

| Item | Cases |
| --- | --- |
| What it prints reaches a pipe or a file when the program ends | every case, through `axp_run` |
| A write to stdout that fails is not an error: the status is what it would have been | `closed-stdout` |
| On stderr: `axp read error: -1 <reason>`, `axp write error: -1 <reason>`, `Error on written value <value>` | **unverified**: stderr is log, which the checks never compare. The Port writes the same texts. |

## Screens

None.

## Signals

| Item | Cases |
| --- | --- |
| `SIGPIPE` kills it when it writes to a pipe nobody reads | `closed-pipe` |
| It handles no signal: every other one keeps its default action | **unverified** by a case of its own: under qemu it never waits on anything a case could hold it at. The shared entry point leaves every signal at its default, and the cases of `tree` and `pressMenu2Kill` cover that. |

## Exit codes

| Item | Cases |
| --- | --- |
| 0 after the usage and the registers, whatever could be read | `no-arguments`, `closed-stdout` |
| 0 after a read or a write that works | **unverified**: only the device has the chip. |
| 1 when the read or the write fails | `read`, `write`, `set-bits` |
| Killed by `SIGPIPE` (141 to a shell) | `closed-pipe` |
