# Intended differences of `cpuclock`

None known. One is possible and **unverified**:

- No LPF in any register: the C divides by zero. Under qemu that kills it with `SIGSEGV` (status 139 to a shell), taken by hand on the development Mac, and the Port kills itself with `SIGSEGV` there. On the device the C's division goes through its `libgcc`, which may raise `SIGFPE` instead (status 136); if it does, the Port differs in the signal and the status, nowhere else. It cannot be checked: see the manual session.

Two things the Port does on purpose to stay the same, so that no one takes them for differences:

- Where the C reads its registers through a mapping that failed, or divides by zero because no register holds an LPF, it dies from `SIGSEGV`. The Port cannot do either in safe Rust, so at those two places it kills itself with that same signal (`onion_platform::mman::fault`). Under qemu that is what the C does; on the device, for the division, see above.
- The Port closes `/dev/mem` once it is mapped, where the C keeps it open until it ends. The mapping outlives the file either way, and the program starts no other.
