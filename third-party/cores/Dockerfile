# The images that build and pre-screen libretro Cores for the device. Both are
# native arm64: on the development Mac they run in colima's VM without
# emulation, unlike the toolchain image, which is amd64 only.
#
#   --target build   Debian 10 with Debian's cross GCC 8.3 and glibc 2.28, the
#                    versions the device has; build-core.sh runs in it
#   --target screen  Debian 12's qemu-arm with the instruction-count plugin,
#                    miniretro and ffmpeg; screen-core.sh runs in it
#
# build-core.sh and screen-core.sh build these images; never build them by hand.

FROM debian:buster@sha256:58ce6f1271ae1c8a2006ff7d3e54e9874d839f573d8009c20154ad0f2fb0a225 AS build

# Debian 10 is archived: its packages are served from archive.debian.org only.
# The base image carries security updates, so that archive is listed too.
RUN printf '%s\n' \
        'deb http://archive.debian.org/debian buster main' \
        'deb http://archive.debian.org/debian-security buster/updates main' \
        > /etc/apt/sources.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        gcc-8-arm-linux-gnueabihf g++-8-arm-linux-gnueabihf libc6-dev-armhf-cross \
        build-essential bc ca-certificates file git perl python3 \
    && rm -rf /var/lib/apt/lists/*

# miniretro, a libretro frontend without a screen, runs a Core for the
# pre-screen. It is built for the device's ARM, with its own libstdc++.
RUN git clone --quiet https://github.com/davidgfnet/miniretro.git /tmp/miniretro \
    && cd /tmp/miniretro \
    && git checkout --quiet bf278c52c0d33db16bcbac641c46f348b19810a6 \
    && arm-linux-gnueabihf-g++-8 -O2 -o /usr/local/bin/miniretro \
        miniretro.cc util.cc loader.cc -ldl -static-libstdc++ -static-libgcc \
    && rm -rf /tmp/miniretro

FROM debian:bookworm-slim@sha256:e67eeead736ff7bbe258ef088bff683635c561b1fcfefad0806c1df4ab49ce0e AS screen

# qemu-user is the dynamic qemu, which loads TCG plugins (the static one
# cannot). miniretro records audio through ffmpeg; python3 unpacks RetroArch's
# savestates.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        qemu-user ffmpeg time gcc libc6-dev libglib2.0-dev pkg-config python3 wget ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# QEMU's own instruction counter, built against the plugin API of the same
# QEMU release (7.2) as the installed qemu-user.
RUN mkdir /tmp/insn && cd /tmp/insn \
    && wget -q https://raw.githubusercontent.com/qemu/qemu/v7.2.0/tests/plugin/insn.c \
    && wget -q https://raw.githubusercontent.com/qemu/qemu/v7.2.0/include/qemu/qemu-plugin.h \
    && gcc -O2 -shared -fPIC -I. $(pkg-config --cflags glib-2.0) insn.c \
        -o /usr/local/lib/libinsn.so $(pkg-config --libs glib-2.0) \
    && rm -rf /tmp/insn

# The device's glibc 2.28, for qemu-arm -L, and miniretro.
COPY --from=build /usr/arm-linux-gnueabihf /usr/arm-linux-gnueabihf
COPY --from=build /usr/local/bin/miniretro /usr/local/bin/miniretro
