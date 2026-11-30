# The derived toolchain image: Upstream's toolchain image plus the Rust pinned
# in rust-toolchain.toml and qemu-arm, so the C, the Cargo workspace and the
# Parity checks all build and run in one container.
#
# This file and rust-toolchain.toml are the whole build context, and a hash of
# the two is the image's tag. Build it with .github/scripts/toolchain.sh (or
# `make toolchain`), never by hand: only `ci` pushes it.

# qemu-arm runs the ARM binaries. Debian 10, which Upstream's image is built
# on, only has qemu 3.1, so the static binary comes from Debian 12.
FROM debian:bookworm-slim@sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e AS qemu
RUN apt-get update \
    && apt-get install -y --no-install-recommends qemu-user-static \
    && rm -rf /var/lib/apt/lists/*

# Upstream's image: the one Docker Hub served under the tag `latest` on
# 2026-11-30, built on 2026-01-20.
FROM aemiii91/miyoomini-toolchain@sha256:e5123590ad75d27f0f4c91196e3119a255cad45f3ae15243e29a8e0a2ec50132

# ONION_TOOLCHAIN tells the makefiles they are already inside this image.
# The cross GCC links the Rust and compiles any C a crate brings.
ENV ONION_TOOLCHAIN=1 \
    RUSTUP_HOME=/opt/rustup \
    CARGO_HOME=/opt/cargo \
    PATH=/opt/cargo/bin:$PATH \
    CC_armv7_unknown_linux_gnueabihf=/opt/miyoomini-toolchain/usr/bin/arm-linux-gnueabihf-gcc \
    AR_armv7_unknown_linux_gnueabihf=/opt/miyoomini-toolchain/usr/bin/arm-linux-gnueabihf-ar

# This RUN has to come before any COPY: docker's legacy builder, on a machine
# that emulates the image's platform, cannot commit a COPY made straight onto
# Upstream's image.
RUN wget -q -O /tmp/rustup-init \
        https://static.rust-lang.org/rustup/archive/1.29.3/x86_64-unknown-linux-gnu/rustup-init \
    && echo "b1c8cb14e30889e7e2999e6b69e62d9e9b9ffc0f4df8180564d306d9680e6c55  /tmp/rustup-init" | sha256sum -c - \
    && chmod +x /tmp/rustup-init \
    && /tmp/rustup-init -y --no-modify-path --profile minimal --default-toolchain none \
    && rm /tmp/rustup-init

# The toolchain, its components and its targets are the ones the workspace
# pins, installed from that very file and made the default.
COPY rust-toolchain.toml /opt/rustup/pinned/rust-toolchain.toml
RUN cd /opt/rustup/pinned \
    && rustup toolchain install \
    && rustup default "$(rustup show active-toolchain | cut -d' ' -f1)"

COPY --from=qemu /usr/bin/qemu-arm-static /usr/local/bin/qemu-arm
