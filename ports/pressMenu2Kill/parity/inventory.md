# Observable surface of `pressMenu2Kill`

Written from `src/pressMenu2Kill/pressMenu2Kill.c` as the Fork adopted it (tag `port-base`), before porting. Every item names the cases in `cases/` that cover it, or is marked **unverified** with the reason.

The scripts that call it start it in the background next to a program with no way out of its own, and end it with `pkill -9 pressMenu2Kill` when that program ends first: the launcher of the 240pSuite package (`pressMenu2Kill retroarch`), `romscripts/Scraper.sh` (`pressMenu2Kill st`) and the six netplay scripts (`pressMenu2Kill $(basename $0)`).

The cases fake what is around the program from outside it (`fakes.sh`): the input device is a file or a pipe at the real path, `/dev/input/event0`, and `pkill` is a script first on `PATH` that writes down how it was called.

## Arguments and options

| Item | Cases |
| --- | --- |
| No arguments: usage on stdout with the name the program was run under, exit 1, the input device is not touched | `no-arguments`, `closed-stdout` |
| The first argument is the name to kill: on a press of MENU it runs `pkill -9 -f <name>` | `menu-press` |
| Every other argument is ignored | `more-arguments` |
| The name is bytes and need not be UTF-8 | `name-that-is-not-utf8` |
| An empty name is a name | `empty-name` |
| The command line is cut at 255 bytes, 243 of them the name's, wherever that falls | `long-name` |
| The command line is read by a shell called `sh`: the name's spaces split it into more arguments, and what the shell understands in the name, the shell does | `name-is-shell-text` |
| It has no options: a first argument that looks like one is the name | **unverified** by a case of its own: nothing in the C looks at the argument, and `name-is-shell-text` and `empty-name` already pass names that are not a program's. |

## Files read and written

| Item | Cases |
| --- | --- |
| Reads `/dev/input/event0`, opened for reading only, 16 bytes at a time: one read, one event | `menu-press`, `events-are-16-bytes` |
| An event counts when its type is `EV_KEY`, its value 1 (pressed) and its code 1 (`KEY_ESC`, the MENU button), each compared whole. Everything else is read and ignored | `other-events` |
| It waits on the device for as long as no such event comes | `waits-for-the-press` |
| It stops reading at the first press: the command runs once | `first-press-only` |
| A read that brings no event, or part of one, ends it with status 0 and nobody killed: the end of a file, a pipe with 8 bytes | `other-events`, `part-of-an-event`, `events-are-16-bytes` |
| With no device to open, the same | `no-input-device` |
| Writes no file | `menu-press` |
| The device as the kernel gives it: a character device whose reads wait and always bring whole events, with the time filled in | **unverified**: the development machine has no input device, and the checks must not read a real one. The cases give the same bytes through a file and a pipe. The manual session presses the real button. |
| A read of the device that fails once it is open (the device goes away) ends it with status 0 | **unverified**: it cannot be provoked with a file or a pipe. The C and the Port take the same path as for a read that brings no event, and the shared module's unit tests cover a failing read. |

## The command it runs

| Item | Cases |
| --- | --- |
| The command runs through `sh -c`, found as `/bin/sh`, with the program's environment, and `pkill` is whichever one `PATH` gives | `menu-press`, `name-is-shell-text` |
| What the command prints on stdout comes out of the program's stdout | `name-is-shell-text` |
| How the command ends does not matter: the status is 0 | `pkill-that-fails`, `long-name` |
| While the command runs the program ignores `SIGINT` and `SIGQUIT`, and the command gets them not ignored when the program had them so | `interrupted-while-killing` |
| A program started with `SIGINT` or `SIGQUIT` ignored, as the scripts start it, hands them on ignored to the command | **unverified** by a case: the harness always starts the program with both at their default. The unit tests of `system` cover it (`the_command_gets_the_signals_as_the_caller_had_them`). |
| The real `pkill`: BusyBox's on the device, which with `-f` matches whole command lines, the program's own among them | **unverified**: the cases never run a `pkill` that kills. The command line the Port runs is byte for byte the C's, under the same process names. The manual session runs it. |
| No shell at `/bin/sh` | **unverified**: the checks need that shell themselves. The C's `system` reports it in a status the program does not look at, and so does the Port's. |

## Standard output and standard error

| Item | Cases |
| --- | --- |
| The usage line is all it prints, on stdout, and a write of it that fails is not an error | `no-arguments`, `closed-stdout` |
| It writes nothing on stderr itself; the shell and `pkill` may | **unverified**: stderr is log, and the checks never compare it. `long-name` makes the shell complain and checks what goes with it: the status, and that nobody is killed. |

## Screens

None.

## Signals

| Item | Cases |
| --- | --- |
| It handles no signal while it waits: one that ends a process ends it, and nobody is killed | `killed-while-waiting` |
| `SIGKILL`, which is what the scripts send | **unverified** by a case: the harness cannot hand that signal on to the program. No program can handle it, so there is nothing for the Port to do differently. The manual session ends it the scripts' way. |
| `SIGINT` and `SIGQUIT` while the command runs | `interrupted-while-killing` |

## Exit codes

| Item | Cases |
| --- | --- |
| 0 after the press, however the command ended | `menu-press`, `pkill-that-fails` |
| 0 when the device gives no more events or cannot be opened | `other-events`, `no-input-device`, `part-of-an-event` |
| 1 with no arguments | `no-arguments`, `closed-stdout` |
| Killed by a signal (143 to a shell for `SIGTERM`) | `killed-while-waiting` |
