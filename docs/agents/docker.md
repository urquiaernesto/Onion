# Docker

Docker down is never a blocker. Start it with `colima start` (the Docker context is `colima`; `docker info` confirms it is up), then run the Docker builds and tests. Don't skip or defer a Docker step because Docker was unreachable.

- BusyBox: `third-party/busybox/build-busybox.sh` builds in colima's arm64 VM; the BusyBox `*.test.sh` that need Docker run once it is up.
- The Onion package (`make dist` in the amd64 `aemiii91/miyoomini-toolchain` image): on the Mac, `make with-toolchain` fails on colima's mount of the tree (`sed -i` cannot make its temporary file), so copy the tree into the container instead of mounting it. Under amd64 emulation the toolchain's gcc can segfault on RetroArch; `ci` builds the full package.
