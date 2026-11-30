# Ports are separate binaries in a workspace outside `src/`

The Rust lives in one Cargo workspace at the repo root: Ports in `ports/<program>/`, shared code in `crates/`. `src/` keeps a single rule, that everything in it is Upstream C not yet ported, so a file that reappears or arrives there in a Sync is pending work by definition. Each Port is its own static binary on stable Rust, and the shared code is four crates cut along the `unsafe` boundary of ADR 0004: `onion-platform` is the only one that allows `unsafe`, and `onion-system`, `onion-ui` and `onion-gamename` forbid it, as every Port does.

## Considered Options

- **Ports in place, under `src/<program>/`.** Rejected: `src/` would mix C and Rust for the whole migration, and the shared Rust could not live in `src/common` anyway, because that C stays in the tree until the last program is ported.
- **One multicall binary.** Rejected: the SD card is FAT32, with no symlinks or hard links, and the binaries install into three places (`.tmp_update/bin`, package folders under `App/`, the installer's `bin`). The multicall binary would be copied whole under every name, which costs more space than separate binaries.
- **A shared `libstd.so`.** Rejected: it brings each program down to about 22 KB, but it rules out `panic = "abort"` and ties every binary to one exact toolchain.
- **Port `src/common` up front as one crate.** Rejected: it is 8,450 lines with no Parity of its own, part of it dead code. A shared module is ported with the first Port that needs it and is verified through that Port.

## Consequences

- The Ports come to roughly 10 to 15 MB in total, against 1.5 MB for the C today. A Port that bundles SQLite is about 1.5 MB.
- A Port keeps the structure of its C, the same split into files and the same function names in `snake_case`, so an Upstream diff points at the place to change. Inside each function the code is idiomatic Rust.
- Upstream changes to `src/common` merge cleanly even when Ports already carry that logic, so `crates/common-map.md` maps every file of `src/common` to the Rust module that replaces it, or records that it has none. At a Sync the diff of `src/common` is crossed with that table. Rust modules keep the name of the C file they replace.
- The `main` of every Port is one call to the entry point in `onion-platform`, which restores `SIGPIPE`, sets up the log and turns the result into the exit code.
- `onion-ui` draws to an in-memory surface and only `onion-platform` blits it to `/dev/fb0`, so the workspace compiles and runs its tests on the development machine. Device paths are constants identical to the C's; inputs are faked from outside the program.
- Dependencies are a closed list declared once in `[workspace.dependencies]`. Async runtimes and convenience crates for errors or arguments are excluded: arguments are parsed by hand so a Port accepts exactly what the C accepts.
