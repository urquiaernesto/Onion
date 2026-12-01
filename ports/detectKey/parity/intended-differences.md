# Intended differences of `detectKey`

Two, both where the C goes outside its own memory. In both the Port answers what the scripts already make of the C there: the key is not held.

## With no input device it ends with status 1

**What differs.** The C does not look at what `fopen` returns. When `/dev/input/event0` cannot be opened it hands `NULL` to `fileno`, which reads through it, and the program dies from `SIGSEGV`: 139 to a shell, which also says so on stderr. The Port ends with status 1 and says nothing.

**Why.** Reading through a null pointer is exactly what the migration is for not doing. A script that asks `detectKey 1` and compares the status with 0 takes both for "not held". No case covers it: under the emulation of the development machine the C does not die at that point but stops for good, so no Reference capture can be taken. That the C dies there is read from its source and from the C library's `fileno`, not seen in a capture.

## A key with no place in the state of the keys is never held

**What differs.** The state of the keys is 96 bytes, a bit for each key from 0 to 767. For a key of 768 or more, or of -8 or less, the C reads the byte that many places past or before its array: whatever the stack holds there, or memory that is not the program's, which kills it. So its status is 0, 1 or a death from `SIGSEGV`, depending on the build and the number. The Port's is always 1.

**Why.** A Rust behaviour: there is no reading outside an array, and nothing there worth reproducing. No key code is above 767, and the scripts only ever ask for 1. The keys from -7 to -1 are no difference: the C finds no bit to look at for them and answers 1 too, which the case `keys-below-zero` checks. No case covers the others: what the C answers is not something that repeats.
