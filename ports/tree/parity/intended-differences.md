# Intended differences of `tree`

One.

## Running out of memory

**What differs.** When memory runs out, the C dies from `SIGSEGV`: it never checks `malloc` and writes through the `NULL` it gets. The Port dies from `SIGABRT`.

**Why.** A Rust behaviour: a failed allocation aborts the process. Reproducing the C's write through a null pointer is exactly what the migration is for not doing. No case covers it: it cannot be provoked in a way that repeats.
