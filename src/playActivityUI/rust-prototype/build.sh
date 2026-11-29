#!/bin/sh
# PROTOTYPE. One command: cross-compile the Port inside the derived image.
# Output: target/armv7-unknown-linux-gnueabihf/release/playActivityUI
set -e
cd "$(dirname "$0")"
docker image inspect onion-rust-prototype >/dev/null 2>&1 ||
    docker build --platform linux/amd64 -t onion-rust-prototype .
docker run --rm --platform linux/amd64 \
    -v "$PWD":/work -v onion-rust-prototype-cargo:/opt/cargo/registry \
    -w /work onion-rust-prototype \
    cargo build --release --target armv7-unknown-linux-gnueabihf
ls -l target/armv7-unknown-linux-gnueabihf/release/playActivityUI
