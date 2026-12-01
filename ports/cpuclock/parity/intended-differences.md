# Intended differences of `cpuclock`

None.

Two things the Port does on purpose to stay the same, so that no one takes them for differences:

- Where the C reads its registers through a mapping that failed, or divides by zero because no register holds an LPF, it dies from `SIGSEGV`. The Port cannot do either in safe Rust, so at those two places it kills itself with that same signal (`onion_platform::mman::fault`). Under qemu that is what the C does; on the device see the inventory.
- The Port closes `/dev/mem` once it is mapped, where the C keeps it open until it ends. The mapping outlives the file either way, and the program starts no other.
