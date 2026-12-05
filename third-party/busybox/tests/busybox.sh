# Sourced by the *.test.sh of the BusyBox recipe that need a built BusyBox,
# after lib.sh: a variant folder as build-busybox.sh leaves it, fakes of the
# tools check-busybox.sh runs on it, and shims that fail a tool's call.

# A BusyBox as the cross binutils and qemu describe it, built right. Each part
# can be replaced before the fakes are written: ATTRIBUTES (readelf -A),
# NEEDED (readelf -d), VERSIONS (objdump -T), APPLETS (busybox --list under
# qemu), LINES (compile-lines.txt).
ATTRIBUTES='Attribute Section: aeabi
File Attributes
  Tag_CPU_name: "7-A"
  Tag_CPU_arch: v7
  Tag_CPU_arch_profile: Application
  Tag_FP_arch: VFPv4
  Tag_Advanced_SIMD_arch: NEONv1 with Fused-MAC
  Tag_ABI_VFP_args: VFP registers
  Tag_DIV_use: Allowed in v7-A with integer division extension
  Tag_Virtualization_use: TrustZone and Virtualization Extensions'
NEEDED=' 0x00000001 (NEEDED)                     Shared library: [libm.so.6]
 0x00000001 (NEEDED)                     Shared library: [libresolv.so.2]
 0x00000001 (NEEDED)                     Shared library: [libc.so.6]'
VERSIONS='00000000      DF *UND*	00000000  GLIBC_2.4   memcpy
00000000      DF *UND*	00000000  GLIBC_2.28  fcntl64'
# Every applet of the Stock firmware's 1.20.2 but catv, which 1.38.0 dropped.
APPLETS=$(grep -v '^#' "$RECIPE/applets-1.20.2.txt" | grep -vx catv)
CPU='-marm -march=armv7ve -mtune=cortex-a7 -mfpu=neon-vfpv4 -mfloat-abi=hard'
LINES="arm-linux-gnueabihf-gcc-8 -Os -c -o a.o a.c $CPU -O2
arm-linux-gnueabihf-gcc-8 -nostdlib -r -o built-in.o a.o $CPU -O2
arm-linux-gnueabihf-gcc-8 -o busybox_unstripped -Wl,--start-group built-in.o -Wl,--end-group $CPU -O2"

# A fake of a tool that reads the binary starts by reading it, the last of
# its arguments, as the real one does.
READS_THE_BINARY='for binary; do :; done
[ -r "$binary" ] || { echo "${0##*/}: $binary: Permission denied" >&2; exit 1; }'

# variant: the variant folder v/ as build-busybox.sh leaves it, and the tools
# that read its binary.
variant() {
	mkdir -p v
	echo 'not really ARM' > v/busybox
	printf '%s\n' "$LINES" > v/compile-lines.txt
	fake arm-linux-gnueabihf-readelf <<FAKE
#!/bin/bash
$READS_THE_BINARY
case \$1 in
	-A) printf '%s\n' "$ATTRIBUTES" ;;
	-d) printf '%s\n' "$NEEDED" ;;
esac
FAKE
	fake arm-linux-gnueabihf-objdump <<FAKE
#!/bin/bash
$READS_THE_BINARY
printf '%s\n' "$VERSIONS"
FAKE
	# qemu-arm-static -L <root> <busybox> --list
	fake qemu-arm-static <<FAKE
#!/bin/bash
[ "\$1 \$2 \$4" = '-L /usr/arm-linux-gnueabihf --list' ] || exit 1
[ -r "\$3" ] || { echo "qemu: \$3: Permission denied" >&2; exit 1; }
printf '%s\n' "$APPLETS"
FAKE
}

# shims <tool>...: a shim per tool in shims/, ahead of bin/ on PATH, that
# counts its calls in counts/<tool> and fails the one FAULT_AT names, as
# <tool>:<n>, with status 2 and nothing printed. A shim runs no command of
# its own, so that any tool can be shimmed.
shims() {
	local tool real
	mkdir -p shims counts
	for tool in "$@"; do
		real=$sandbox/bin/$tool
		[ -x "$real" ] || real=$(command -v "$tool")
		cat > "shims/$tool" << SHIM
#!/bin/bash
n=0
[ ! -f "$sandbox/counts/$tool" ] || read -r n < "$sandbox/counts/$tool"
n=\$((n + 1))
echo "\$n" > "$sandbox/counts/$tool"
[ "\${FAULT_AT:-}" != "$tool:\$n" ] || exit 2
exec "$real" "\$@"
SHIM
		chmod +x "shims/$tool"
	done
}
