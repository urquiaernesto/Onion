# Intended differences of `pressMenu2Kill`

Two, both in what the command it runs is handed. Neither can be seen by `pkill` doing its work, by the scripts or on the screen.

## The command does not get the input device

**What differs.** The C opens `/dev/input/event0` without `O_CLOEXEC` and never closes it before the command runs, so the shell and `pkill` are started with the device open as one more file descriptor. The Port's are not.

**Why.** A Rust behaviour: the standard library opens every file close-on-exec. The descriptor is of no use to the command, and a leaked one is what that default is there to prevent. No case covers it: the fake `pkill` would have to list its descriptors, which differ between the C and the Port under qemu for reasons that are the emulator's.

## `SIGCHLD` is not held back while the command runs

**What differs.** The C library's `system` blocks `SIGCHLD` in the caller until the command ends. The shared `system` of the Ports does not.

**Why.** The program has no handler for `SIGCHLD` and no other child, so the block changes nothing it does. It is left out of the shared code until a Port needs it. No case covers it: nothing observable differs.
