# Intended differences of `sendUDP`

Four.

## No message among the arguments

**What differs.** `sendUDP -p 55355`, or any other arguments with no message among them, makes the C go on with a pointer it never set. Where the address is not one or the ping is not answered, the C fails before it reads that pointer: three tries, then exit 1. Where the ping is answered it reads it, and what happens then is anybody's guess: under qemu it hung. The Port prints the usage and exits 1 at once, whatever the server does.

**Why.** There is no behaviour to reproduce where the C reads the pointer, and failing is what the C does everywhere else. The Port fails as soon as it knows, so the same mistake always ends the same way. The case `no-message` covers what both do: exit 1 and nothing printed. What differs is the time it takes and the text on stderr.

## The text after `Invalid IP address:`

**What differs.** For an address that is not one, the C prints `Invalid IP address:` followed by whatever error the C library last recorded, because the function that refused the address records none: `Success` on the first try and, under qemu, `Invalid argument` on the two that follow. The Port prints `Invalid IP address: Success` on every try.

**Why.** The text after the colon says nothing about the address and depends on what ran before. It is on stderr, which is log.

## An answer that fills the size given to `-r`

**What differs.** The C writes a NUL after the answer, which is one byte past its buffer when the answer is as long as the size, or longer and cut to it. The Port keeps the answer and its length and writes nothing past it. What is printed is the same: the case `response-longer-than-asked` covers it.

**Why.** Writing past a buffer is exactly what the migration is for not doing.

## Running out of memory

**What differs.** The C checks its one `malloc`, the answer's buffer, and so does the Port: both print an error and exit 1. Any other allocation that fails in the Port aborts it with `SIGABRT`, where the C has no other allocation of its own.

**Why.** A Rust behaviour: a failed allocation aborts the process. No case covers it: it cannot be provoked in a way that repeats.
