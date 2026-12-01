# Development machine

What the development Mac runs, and what only `ci` can prove. Observed on 2026-11-30 while building ticket #38: correct a line here when it stops being true.

## Docker

- Docker runs through colima, and colima is often stopped. Before the first command that needs the toolchain image, run `colima status`; when it is stopped, `colima start --cpu 6 --memory 8`.
- The toolchain image is `linux/amd64` only and the Mac is Apple Silicon, so everything inside the image is emulated. It is slow.
- The emulated cross GCC and its linker crash at random with a segmentation fault, each time in a different file. Run the command again: a crash is the emulation, never a finding about the code.
- A crashed GCC leaves a file named `core` in the tree. Delete it before you commit.
- When an emulated ARM program should die from a signal (`SIGBUS` from an unaligned read, `SIGSEGV`, a division by zero), qemu hangs at 0% CPU instead. This is a limit of the emulation on the Mac, not a bug of the Port or of the C to chase. `tools/run-arm.sh` bounds every run, `make parity` and the ARM tests alike: after `RUN_ARM_TIMEOUT` seconds (the script says the default) the run fails and its stderr says `sending signal`. A Reference capture for an input that kills the C under qemu is taken on the device, by a ticket that has the device, the way `ports/pippi/parity/on-device.sh` does it.
- Leave no container running: `docker ps` is empty when you hand back.
- While the GHCR package `onion-toolchain` is private, the first call to `.github/scripts/in-toolchain.sh` builds the image on the Mac instead of pulling it.

## What runs where

The commands are the ones in `.github/workflows/ci.yml`. This table says where each can be trusted.

| Check | On the Mac | Note |
| --- | --- | --- |
| `cargo build`, `test`, `fmt --check`, `clippy`, native | yes | `rust-toolchain.toml` makes rustup install the pinned Rust |
| `.github/scripts/tests/run.sh` | yes | bash, git and make only |
| `make parity` | yes | runs itself inside the image |
| The ARM build, Clippy and tests under qemu | yes | through `.github/scripts/in-toolchain.sh`; expect retries |
| `make`, `make build`, `make dist`, `make release` | no | see below |

A full `make` does not finish on the Mac, for two reasons that come from the machine:

- Upstream's `Makefile` runs `sed -i` in its setup step, which cannot create its temp file on colima's mount of the work tree.
- The RetroArch build is long enough that the emulated GCC crashes before it ends.

So the complete build is proven only by `ci`. To get that proof for a ticket, open its pull request against the integration branch: see "Waves and Port tickets" in `issue-tracker.md`.

## Not installed

`qemu-arm`, `actionlint` and `shellcheck`. Run them from a container or install them into a temp directory.

## Several agents at once

Every worktree has its own `target/`, and all emulated builds share the VM's 6 CPUs. An orchestrator starts at most four implementers at a time. Four is a starting point, not a measurement.

A delegate that failed on the account's usage limit is paused, not dead: when the limit resets, its task resumes by itself and starts its ticket over, even one already merged. Before starting its replacement, cancel its task (`task_cancel`) and remove its worktree, so exactly one agent holds each ticket.
