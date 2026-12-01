# Observable surface of `detectKey`

Written from `src/detectKey/detectKey.c` as the Fork adopted it (tag `port-base`), before porting. Every item names the cases in `cases/` that cover it, or is marked **unverified** with the reason.

Two scripts call it, both as `detectKey 1` and both for its status alone: `runtime.sh` at boot, where MENU held makes the device forget the game it would resume, and the installer's `install.sh`, where MENU held brings up the choice between update and reinstall. It is installed in `.tmp_update/bin` and in the installer's `bin`.

The program asks the input device one question, which keys are held right now, with the `EVIOCGKEY` ioctl. Only the kernel's own input devices answer it, and the development machine cannot make one: the toolchain image has no `/dev/uinput`, and neither do the machines `ci` runs on. So the cases fake the device from outside the program (`fakes.sh`) with what they can put at the real path, `/dev/input/event0`: a file or a directory, which refuse the question. They cover everything up to a key that is held. That one is the manual session's.

## Arguments and options

| Item | Cases |
| --- | --- |
| No arguments: usage on stdout, with the name `detectKey` whatever the program was run under, exit 1, the input device is not needed | `no-arguments`, `no-input-device-no-arguments`, `closed-stdout` |
| The first argument is the key, a key code of `<linux/input-event-codes.h>`, read as `atoi` reads it: blanks, one sign, digits up to the first byte that is not one, 0 when there are none | `key-is-read-as-a-number` |
| The key is bytes and need not be UTF-8 | `key-is-read-as-a-number` |
| Every other argument is ignored | `more-arguments` |
| It has no options: a first argument that looks like one is a key, 0 | `key-is-read-as-a-number` (`-`, `abc`) |
| The keys from 0 to 767 (`KEY_MAX`) each have a bit in the state of the keys | `key-is-read-as-a-number` for both ends, on a device that does not answer. **Unverified** on one that does: see below. |
| The keys from -7 to -1: the first byte of the state, and a shift by a negative number that leaves no bit to look at. Never held | `keys-below-zero` |
| A key of 768 or more, or of -8 or less: the C reads the memory around its 96 bytes of state, or dies trying | **unverified**: an Intended difference, and what the C answers is whatever its stack holds. The Port's side is the manual session's. |
| A number too large for 32 bits: the device's `atoi` stops at the largest or the smallest there is, which is a key with no place in the state | **unverified**, as the item above. The unit tests of `atoi` cover where it stops. |

## Files read and written

| Item | Cases |
| --- | --- |
| Opens `/dev/input/event0` for reading only and never reads from it: events waiting there are not the state of the keys | `device-with-events` |
| A device that refuses the question, or anything else that can be opened for reading, is a device with no key held | `device-that-does-not-answer`, `device-is-a-directory` |
| Writes no file | `device-that-does-not-answer` |
| The question is `EVIOCGKEY` for 96 bytes, and the kernel's answer has the key `code` in the bit `code % 8` of the byte `code / 8` | **unverified**: nothing on the development machine answers it (see above). A unit test of the shared module holds the request to the number the kernel knows it by, `0x80604518`. The manual session holds real buttons. |
| With no device to open, the C dies: it hands the `NULL` it got from `fopen` to `fileno` | **unverified**: an Intended difference. Under the emulation of the development machine the C does not even die there, it stops for good, so a case could never get its Reference capture. |

## Standard output and standard error

| Item | Cases |
| --- | --- |
| The usage line is all it prints, on stdout, and a write of it that fails is not an error | `no-arguments`, `closed-stdout` |
| With a key it prints nothing | `device-that-does-not-answer` |
| It writes nothing on stderr | **unverified**: stderr is log, and the checks never compare it. |

## Screens

None.

## Signals

| Item | Cases |
| --- | --- |
| It handles no signal and never waits: it asks once and ends | **unverified**: there is no moment at which a case could send it a signal. |

## Exit codes

| Item | Cases |
| --- | --- |
| 0 when the key is held | **unverified**: it takes a device that answers (see above). The manual session. |
| 1 when it is not, and when the device does not answer | `device-that-does-not-answer`, `device-with-events`, `device-is-a-directory`, `key-is-read-as-a-number`, `keys-below-zero`, `more-arguments` |
| 1 with no arguments | `no-arguments`, `no-input-device-no-arguments`, `closed-stdout` |
| Killed by `SIGSEGV` with a key and no input device (the C) | **unverified**: an Intended difference, see "Files read and written". |
