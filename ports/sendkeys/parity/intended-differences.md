# Intended differences of `sendkeys`

Three. None can be seen by keymon, by the programs that read the input device or on the screen.

## The time of a written event is zero

**What differs.** The C fills in the type, the code and the value of each `struct input_event` and never its time, so the first 8 of the 16 bytes it writes are whatever its stack held. The Port writes zeroes there.

**Why.** Reading memory that was never written is exactly what the migration is for not doing, and there is no value to reproduce: it changes from run to run. The kernel does not read the time of a written event; it stamps its own on what the readers get. The cases leave those 8 bytes out of what they compare.

## More than a hundred pairs are sent

**What differs.** The C keeps its events in an array of 100 on the stack and does not count its arguments: with more than 100 pairs it writes past the array, which is undefined. The Port sends every pair.

**Why.** A Rust behaviour: the events are in a vector that grows. The alternatives were to reproduce a stack overflow or to invent a limit and an error the C does not have. No case covers it: what the C does there does not repeat. `a-hundred-keys` covers the most the C can hold.

## The debug line names the Rust file

**What differs.** In a build with debug logging (`make dev`), the line logged for each event starts with `sendkeys.c:32>` in the C and with the path and line of `sendkeys.rs` in the Port. The rest of the line is the same.

**Why.** The shared `printf_debug!` names the file it is used in, as the C's `__FILE__` does, and that file is now another. It is log on stderr, which nothing reads.
