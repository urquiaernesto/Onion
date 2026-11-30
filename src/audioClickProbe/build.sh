#!/bin/sh
# PROTOTYPE. Cross-compile the probe inside the derived image built by
# ../playActivityUI/rust-prototype/build.sh (onion-rust-prototype).
# Output: target/armv7-unknown-linux-gnueabihf/release/clickprobe
set -e
cd "$(dirname "$0")"
docker run --rm --platform linux/amd64 \
    -v "$PWD":/work -v onion-rust-prototype-cargo:/opt/cargo/registry \
    -w /work onion-rust-prototype \
    cargo build --release --target armv7-unknown-linux-gnueabihf
ls -l target/armv7-unknown-linux-gnueabihf/release/clickprobe
