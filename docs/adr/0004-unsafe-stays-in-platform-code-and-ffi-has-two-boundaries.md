# `unsafe` stays in platform code, and FFI has two boundaries

The migration exists for memory safety, so a Port's own code contains no `unsafe`: every program's crate forbids it with `#![forbid(unsafe_code)]`. `unsafe` is allowed only in the shared code that talks to the hardware and the system (framebuffer, evdev, ioctls, `mmap`, FFI), and each block there carries a `// SAFETY:` comment that Clippy's `undocumented_unsafe_blocks` enforces as an error. FFI exists at exactly two boundaries: outwards to the vendor's `libshmvar.so`, and inwards from MainUI into the Port of `libgamename`.

## Considered Options

- **Reimplement `libshmvar.so` in Rust over `shmget` and `shmat`.** Rejected: the layout of the shared memory is undocumented and MainUI, which is closed, reads and writes the same segment. A wrong guess would break that channel silently. The library is part of the stock firmware, so it is always on the device. Four hand-written `extern "C"` declarations behind a safe wrapper are the smaller risk.
- **Leave `libgamename` in C++.** Rejected: it is 41 lines whose whole interface is one function, and keeping it would keep a C++ toolchain step for that alone.
- **FFI to `mi_gfx` and `mi_sys` for hardware scaling.** Rejected: `jpg2png`, `pngScale` and `clock` scale in software instead, and the slightly different pixels are an Intended difference of each Port.
- **`bindgen` for the vendor declarations.** Rejected: there are four functions to declare.

## Consequences

- System calls go through maintained crates that already fence their `unsafe` (`rustix`, `memmap2`, `i2cdev`, `signal-hook`). Raw `libc` is the last resort.
- The Port of `libgamename` is a `cdylib` that exports the C++ mangled symbol `_Z11GetGameNamePKcS0_`, because that is the one all four MainUI binaries import, plus `GetGameNameForC`. The strings it returns live as long as the process, as the original's static map did.
- Every binary is built with `panic = "abort"`. A panic inside the `cdylib` would take MainUI down, so its exported functions have no panicking path: on any failure they return `NULL`, as the C++ does for a name it cannot find.
- The Port of `gameNameList` calls the lookup as Rust code instead of loading `libgamename.so` with `dlopen`.
- The policy covers the Fork's own code, not its dependencies: crates with internal `unsafe` are accepted. `rusqlite` with bundled SQLite is the only dependency that compiles C. Adding another one is a new decision.
