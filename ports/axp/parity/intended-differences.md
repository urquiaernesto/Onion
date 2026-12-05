# Intended differences of `axp`

One.

## An argument with no hex digits

**What differs.** When the register or the value has no hex digit (`axp zz`, `axp 21 +`, `axp 21 ""`), the C's `sscanf` leaves the variable as its stack had it, and the C reads or writes whatever register, with whatever value, that happens to be: undefined behaviour, on the power chip. The Port does not touch the chip for that access. It goes on as the C does after an access that failed: `axp read error: -1 Invalid argument` or `axp write error: -1 Invalid argument` on stderr, and status 1. A value with no digits is also complained about first, `Error on written value <value>`, as the C does for a value it cannot write whole. Everything else stays: with `+`, `Bit ` is printed, and the register is read when it was a number.

**Why.** The C's behaviour here is undefined, so it cannot be reproduced, and a write to an unknown register of the power chip can break the device. Under qemu no access works, so what the C prints and its status are the Port's: `register-that-is-not-hex` and `values-in-every-form` show it.
