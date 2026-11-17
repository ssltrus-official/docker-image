#!/bin/sh
set -eu

root_dir=${1:?Usage: verify-elf.sh ROOTFS ARCH}
arch=${2:?Usage: verify-elf.sh ROOTFS ARCH}
case "$arch" in
    amd64) machine='Advanced Micro Devices X86-64' ;;
    arm64) machine=AArch64 ;;
    *) printf 'Unsupported architecture: %s\n' "$arch" >&2; exit 1 ;;
esac

for binary in usr/local/bin/podman usr/local/bin/runc \
    usr/local/libexec/podman/conmon usr/local/libexec/podman/catatonit \
    usr/local/libexec/podman/netavark \
    usr/local/libexec/podman/aardvark-dns; do
    file="$root_dir/$binary"
    test -x "$file"
    readelf -h "$file" > /tmp/podman-elf-header
    grep -Eq "Machine:[[:space:]]+$machine$" /tmp/podman-elf-header
    readelf -l "$file" > /tmp/podman-elf-program
    readelf -d "$file" > /tmp/podman-elf-dynamic
    if grep -Eq '^[[:space:]]*INTERP[[:space:]]' /tmp/podman-elf-program \
        || grep -q '(NEEDED)' /tmp/podman-elf-dynamic; then
        printf 'Dynamic ELF dependency found: %s\n' "$binary" >&2
        exit 1
    fi
    printf 'Verified static linux/%s: %s\n' "$arch" "$binary"
done
