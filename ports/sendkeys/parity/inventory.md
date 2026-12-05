# Observable surface of `sendkeys`

Written from `src/sendkeys/sendkeys.c` as the Fork adopted it (tag `port-base`), before porting. Every item names the cases in `cases/` that cover it, or is marked **unverified** with the reason.

Its one caller is `keymon`, through a shell: `sendkeys <code> <value>` for one button (`keyinput_send`), `sendkeys 1 1, 15 1` and the like to end `drastic`, and `./bin/sendkeys <code> <value> <code> <value> ` for several at once (`keyinput_sendMulti`). No script calls it.

The cases fake what is around the program from outside it (`fakes.sh`): the input device is a file, a pipe, a directory or a link at the real path, `/dev/input/event0`, and the cases print what it holds afterwards, event by event.

## Arguments and options

| Item | Cases |
| --- | --- |
| No arguments: usage on stdout, exit 1, the input device is not touched | `no-arguments`, `closed-stdout` |
| The arguments are pairs, a code and a value. An argument left without its pair is the usage and exit 1, and no pair before it is sent | `half-a-pair` |
| One pair is one event of type `EV_KEY` with that code and that value | `one-key` |
| Several pairs are several events, in the order given | `several-keys`, `as-keymon-calls-it` |
| The values the usage names: 0 released, 1 pressed, 2 repeating. Any other number is sent as it is | `several-keys`, `numbers-out-of-range` |
| Codes and values are read with `atoi`: blanks, a sign, digits up to the first byte that is none; a comma after a number, as keymon writes it, is such a byte. No digits is 0. Nothing is refused | `numbers`, `as-keymon-calls-it` |
| A code keeps its low 16 bits. A value is a signed 32-bit number, and one out of range is the largest or the smallest | `numbers-out-of-range` |
| The arguments are bytes and need not be UTF-8 | `arguments-that-are-not-utf8` |
| It has no options: what looks like one is read as a number | `no-options` |
| A hundred pairs are a hundred events | `a-hundred-keys` |
| More than a hundred pairs | **unverified**: the C keeps the events in an array of 100 on its stack and writes past it, which is undefined and does not repeat. The Port sends them all: see the Intended differences. keymon never comes near that many. |
| The usage names the program `sendkeys` whatever name it was run under | **unverified** by a case of its own: the harness always runs it under that name. The text is a constant in the C and in the Port, and `as-keymon-calls-it` runs it through `./bin/sendkeys`. |

## Files read and written

| Item | Cases |
| --- | --- |
| Writes to `/dev/input/event0`, opened for writing only: not created when missing, not emptied, written from its start | `one-key`, `no-input-device`, `device-that-holds-something` |
| Each event is the 16 bytes of the device's `struct input_event`: the type, the code and the value after 8 bytes of time | `one-key`, `device-that-is-a-pipe` |
| The 8 bytes of time | **unverified**: the C never sets them, so they are whatever its stack held, and the kernel does not read them from a written event. The Port writes zeroes: see the Intended differences. The cases leave those bytes out of what they print. |
| No `SYN_REPORT` follows the events, nor anything else: the device gets 16 bytes per pair | `one-key`, `several-keys` |
| One `write` per event | **unverified**: a file or a pipe cannot tell one write of 32 bytes from two of 16. The Port writes each event through the shared `InputEvent::write`, whose unit tests show it is one write (`an_event_is_written_in_one_write`). |
| A device that cannot be opened, or a write that fails: nothing is said, the remaining events are still tried, and the status is 0 | `no-input-device`, `device-that-cannot-be-written` |
| The device as the kernel gives it: a character device that hands a written event to every program that reads it, keymon and MainUI among them, once a `SYN_REPORT` follows, which the program never writes | **unverified**: the development machine has no input device, and the checks must not write to a real one. The manual session sends real events. |
| Before it ends it calls `sync`: everything the system holds in memory for its disks is written out | **unverified**: nothing a case can see changes. The Port makes the same call, through `rustix`. |
| Reads no file and writes no other | `one-key` |

## Standard output and standard error

| Item | Cases |
| --- | --- |
| The usage is all it prints, on stdout, and a write of it that fails is not an error | `no-arguments`, `closed-stdout` |
| It prints nothing when it sends | `one-key` |
| A build with `LOG_DEBUG` (`make dev`) logs one line per event on stderr before writing it, `sendkeys: code = <code>, value = <value>` after the file and the line it comes from. It never names its log, so no log file is written | **unverified**: stderr is log, the checks never compare it, and they run the release build. The Port logs the same line with the shared `printf_debug!`; the file and the line in front of it are the Rust's: see the Intended differences. |

## Screens

None.

## Signals

| Item | Cases |
| --- | --- |
| It handles no signal: one that ends a process ends it | **unverified** by a case: it never waits on anything a case could hold it at, except the opening of a pipe that nobody reads, which the real device is not. The shared entry point leaves every signal at its default, `SIGPIPE` included, and the cases of `tree` and `pressMenu2Kill` cover that. |

## Exit codes

| Item | Cases |
| --- | --- |
| 0 whenever the arguments are pairs, whatever became of the events | `one-key`, `no-input-device`, `device-that-cannot-be-written` |
| 1 with no arguments or with half a pair | `no-arguments`, `half-a-pair`, `closed-stdout` |
