# Intended differences of `setState`

Two.

## More than 100 apps installed

**What differs.** The C keeps the installed apps in a table with room for 100 and never checks that it is full: with more apps on the SD card it writes past the end of the table, over whatever the program has next in memory. The Port counts every app, and an app past the hundredth has its place like any other.

**Why.** Writing past the end of a table is the kind of memory fault the migration exists to remove, and what the C does there is whatever the overwritten memory makes of it. Tried once under qemu with 150 apps, the C built from `port-base` wrote no state and never ended. No case covers it: a capture of the Port's behaviour cannot be taken from the C. A unit test of `apps.rs` covers the Port's side, and the case `hundred-apps` the most the C has room for.

## Running out of memory

**What differs.** The Port dies from `SIGABRT` when an allocation fails. The C allocates nothing itself: its tables are static.

**Why.** A Rust behaviour: a failed allocation aborts the process. No case covers it: it cannot be provoked in a way that repeats.
