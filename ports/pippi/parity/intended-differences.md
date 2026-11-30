# Intended differences of `pippi`

One.

## Running out of memory for anything but the input

**What differs.** The C checks the one piece of memory it asks for itself, for its input: refused it, it says so on stderr and exits with 1. The Port does that the same way. The memory the C library asks for on its own, the buffers of stdin and stdout, the C does without when it is refused. Refused memory anywhere but for its input, the Port dies from `SIGABRT`.

**Why.** A Rust behaviour: an allocation that fails outside the ones a program checks by hand aborts the process. No case covers it: it cannot be provoked in a way that repeats.
