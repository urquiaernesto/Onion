# Observable surface of `cpuclock`

Written from `src/cpuclock/cpuclock.c` and `src/common/system/device_model.h` as the Fork adopted them (tag `port-base`), before porting. Every item names the cases in `cases/` that cover it, or is marked **unverified** with the reason.

Its callers are scripts that set the clock before a demanding program and back after it: the launcher of the Drastic package (`cpuclock 1500`) and `script/screen_recorder.sh` (`cpuclock 1200`, `cpuclock 1600`). It is installed in `.tmp_update/bin`, on `PATH` in the Terminal app and in a remote shell.

The cases fake what is around the program from outside it (`fakes.sh`), the same way for the C and for the Port: the model is written to `/tmp/deviceModel`; `/dev/mem` is a sparse file whose page at the PLL's address holds its registers; the two cpufreq files are made under the toolchain's sysroot, where qemu finds them in place of `/sys`'s. Nothing touches the hardware.

## Arguments and options

| Item | Cases |
| --- | --- |
| No arguments: prints the clock in MHz and changes nothing | `no-arguments`, `miyoo-mini` |
| One argument: the clock to set, in MHz, read by `atoi` | `set-clock`, `lower-clock`, `arguments-as-atoi-reads-them` |
| From 100 to 2400 MHz, both included; below or above, the usage line on stdout and status 1, with nothing written | `out-of-range`, `post-divider-bands`, `clocks-past-2147` |
| Not a number, an empty argument, a negative or too large number: the usage line | `arguments-as-atoi-reads-them`, `out-of-range` |
| Two arguments or more: the usage line, whatever they are | `more-arguments` |
| It has no options | `more-arguments` passes one; nothing in the C looks for them |

## Files read and written

| Item | Cases |
| --- | --- |
| Reads the model from `/tmp/deviceModel` with `fscanf("%d")`: blanks, a sign, digits up to the first byte that is none, a number too large the largest there is | `device-model-as-fscanf-reads-it` |
| Model 354 (Miyoo Mini Plus) and 283 (Miyoo Mini) take the same path | `set-clock`, `miyoo-mini` |
| Any other model, none, or a file that cannot be read: `This tool is only for Miyoo Mini` on stdout, status 1, nothing else touched | `not-a-miyoo-mini`, `no-device-model`, `device-model-as-a-folder` |
| Maps a page of `/dev/mem` at `0x1F206000`, the PLL's registers, read and write, before it looks at the arguments | `no-registers-and-bad-arguments` and every case that reads or sets the clock |
| Reads the clock from the LPF (`0x2A4`, `0x2A6`) and the post divider (`0x232`) | `no-arguments`, `post-divider-of-the-reading`, `lpf-of-every-size` |
| With the LPF at zero, from the low bytes of `0x2C0` to `0x2C2` | `lpf-in-the-other-registers` |
| The arithmetic of 64 bits whose result is kept in 32 | `lpf-of-every-size` |
| Sets the clock: post divider 2 from 800 MHz, 4 from 400, 8 from 200, 16 below | `post-divider-bands` |
| A larger post divider is set before the LPF, a smaller one after it, one power of two at a time | `lower-clock`, `higher-from-a-large-divider`, `post-divider-bands` |
| The LPF's registers end as the C leaves them, the post divider keeps its bits 4 to 7 and loses its high byte, `0x2B2` keeps its bits | `set-clock`, `other-bits-are-kept` |
| Past 2147 MHz the clock in Hz wraps in the C's `int`, and the LPF is the one that wrapped value gives | `clocks-past-2147`, `post-divider-bands` |
| It polls bit 0 of `0x2BA` until the PLL is done, and only then stores the LPF and reads the clock back | `waits-for-the-pll` |
| A post divider that no power of two leads to the wanted one is shifted forever | `post-divider-that-never-matches` |
| Writes `userspace` to `scaling_governor` and the clock in kHz to `scaling_setspeed`, both in `/sys/devices/system/cpu/cpufreq/policy0/`, before the PLL: from the start of each file, never emptied first, never created | `set-clock`, `cpufreq-files-written-in-place`, `no-cpufreq-files` |
| Writes no other file | `writes-no-file` |
| The order of the writes to the registers, which a file cannot show: only each register's last value is left | **unverified** by a case: the Port's unit tests check the order against the C's, write by write, with a fake of the registers. The manual session sets the clock on the device. |
| The real PLL: the clock really changes, the done bit comes from the hardware, and the clock read back is the one set | **unverified**: only the device has the registers, and the checks must never write a machine's memory. The manual session. |
| The real cpufreq files of the kernel, which take the governor and the speed whole | **unverified**: only the device has them. The manual session. |
| The Miyoo Mini (283) and the Miyoo Mini Flip on hardware | **unverified on hardware**: the cases fake their model. Both take the code path of the Miyoo Mini Plus. |
| No `/dev/mem`, or one it may not open, when it reads or sets the clock: the C reads through the mapping that failed and dies from `SIGSEGV` | **unverified**: under qemu on the development Mac the C's crash hangs the emulator, so the capture cannot be taken there, and so does the Port's. Without the clock to read or set the C does not touch the mapping, and that is covered (`no-registers-and-bad-arguments`). The Port dies from `SIGSEGV` where the C does. On the device `/dev/mem` is always there and the program runs as root. |

## Standard output and standard error

| Item | Cases |
| --- | --- |
| The clock in MHz, or one of two lines (usage, not a Miyoo Mini), on stdout | every case |
| Its output reaches a pipe | `piped-into-head` |
| A write to stdout that fails is not an error: the clock is set all the same | `closed-stdout` |
| It writes nothing on stderr | **unverified**: stderr is log, and the checks never compare it. Nothing in the C writes there. |

## Screens

None.

## Signals

| Item | Cases |
| --- | --- |
| No LPF in any register: the C divides by zero and dies of it | **unverified** by a case. Under qemu the C dies from `SIGSEGV` (139 to a shell), taken by hand on the development Mac. The Port kills itself with the same signal, and on that machine qemu then hangs instead of dying, so a case would stop the checks there forever. The unit test `fault_kills_the_process_with_sigsegv` of the shared code checks the signal natively. On the device what a division by zero does depends on its `libgcc`, which may raise `SIGFPE` instead, and no running CPU has its LPF at zero. |
| It handles no signal: one that ends a process ends it, also while it polls the PLL | `post-divider-that-never-matches` (`SIGTERM` from `timeout`) |

## Exit codes

| Item | Cases |
| --- | --- |
| 0 after printing the clock, or after setting it | `no-arguments`, `set-clock` |
| 1 with the usage line or on a model that is not a Miyoo Mini | `out-of-range`, `more-arguments`, `not-a-miyoo-mini` |
| Killed by `SIGSEGV` with no LPF, or without `/dev/mem` | **unverified**: see above |
