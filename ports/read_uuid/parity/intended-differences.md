# Intended differences of `read_uuid`

Three.

## A serial number longer than 21 bytes

**What differs.** The C gathers the three values in a buffer of 22 bytes, sized for three lines of `0x` and four hex digits, and never checks that they fit: with more, it writes past the end of the buffer, over whatever the program has next on its stack. The Port keeps every byte and prints the whole serial number.

**Why.** Writing past the end of a buffer is the kind of memory fault the migration exists to remove, and what the C does there is whatever the overwritten memory makes of it. Tried under qemu with three values of eight digits (27 bytes), the C built from `port-base` never ended. No case covers it: a capture of the Port's behaviour cannot be taken from the C, and `device.sh` keeps every case within 21 bytes. The manual session checks that the device's values fit.

## The signals the commands start with

**What differs.** The C's `popen` starts each command with the signal mask and the ignored signals the program had. The Port's commands start with no signal blocked and `SIGPIPE` at its default action.

**Why.** Rust's library resets both in every child it starts. It matters only when `read_uuid` itself is started with signals blocked or `SIGPIPE` ignored, which no script of Onion does, and `riu_r` and `awk` read and write nothing that would raise `SIGPIPE`. No case covers it: the harness starts the program with neither.

## Running out of memory

**What differs.** When there is no memory for a copy of what a command printed, the C's `strdup` returns `NULL`, which the C takes for a command that printed nothing: `Error executing command`, exit 1. The Port dies from `SIGABRT`.

**Why.** A Rust behaviour: a failed allocation aborts the process. No case covers it: it cannot be provoked in a way that repeats.
