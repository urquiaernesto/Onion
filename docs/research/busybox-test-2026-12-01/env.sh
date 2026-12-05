# sourced inside the toolchain container: old = the device's BusyBox 1.20.2, new = 1.37.0 static
sysroot=/opt/miyoomini-toolchain/arm-linux-gnueabihf/libc
base=
qemu-arm -L "$sysroot" "$sysroot/lib/ld-linux-armhf.so.3" --verify "$sysroot/lib/libc.so.6" 2>/dev/null || base="-B 0x100000000"
old() { timeout 20 qemu-arm $base -L "$sysroot" "$sysroot/lib/ld-linux-armhf.so.3" /bb/busybox-device-1.20.2 "$@"; }
new() { timeout 20 qemu-arm $base /bb/busybox-new-1.37.0 "$@"; }
