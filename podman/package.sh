#!/bin/sh
set -eu

. /build/sources.lock
: "${TARGETARCH:?TARGETARCH is required}"

doc_dir=usr/local/share/doc/podman-static
cd /rootfs
find . -type f ! -path "./$doc_dir/build/files.sha256" -print0 > /tmp/podman-package-unsorted
sort -z /tmp/podman-package-unsorted > /tmp/podman-package-files
xargs -0 sha256sum < /tmp/podman-package-files > "$doc_dir/build/files.sha256"

archive="podman-$PODMAN_VERSION-linux-$TARGETARCH.tar.gz"
mkdir -p /out /verify
# 归档时间和文件顺序固定，校验清单置于归档之外
tar --sort=name --mtime="@$SOURCE_DATE_EPOCH" --owner=0 --group=0 --numeric-owner \
    -cf /tmp/podman-package.tar .
gzip -n -9 -c /tmp/podman-package.tar > "/out/$archive"
tar -xzf "/out/$archive" -C /verify
(cd /verify && sha256sum -c "$doc_dir/build/files.sha256" > /tmp/podman-checksums.log)
sh /build/verify-elf.sh /verify "$TARGETARCH" > /out/elf-check.txt
cp "/verify/$doc_dir/build/toolchain.txt" /out/toolchain.txt
cp "/verify/$doc_dir/build/alpine-packages.txt" /out/alpine-packages.txt
cp /build/sources.lock /out/sources.lock
cd /out
sha256sum "$archive" > "$archive.sha256"
cat elf-check.txt
cat "$archive.sha256"
