# The image that builds BusyBox for the device. It is native arm64: on the
# development Mac it runs in colima's VM without emulation.
#
#   --target build   Debian 10 with Debian's cross GCC 8.3 and glibc 2.28, the
#                    versions the device has; build-busybox.sh runs in it
#
# This is the Core recipe's build stage (third-party/cores/Dockerfile on
# integration/cores-1), the same base pinned by the same sha256 and the same
# first layer, plus what BusyBox alone needs. The Core recipe has not reached
# main yet, so it cannot be shared: when integration/cores-1 lands, the two
# images are to become one, and this file goes.
#
# build-busybox.sh builds this image; never build it by hand.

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

# BusyBox only: curl fetches the tarball and bzip2 opens it. qemu-arm-static
# runs the ARM binary to ask it its applets (`busybox --list`), against the
# device's glibc 2.28 in /usr/arm-linux-gnueabihf.
RUN apt-get update \
    && apt-get install -y --no-install-recommends curl bzip2 qemu-user-static \
    && rm -rf /var/lib/apt/lists/*
