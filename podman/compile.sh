#!/bin/sh
set -eu

. /build/sources.lock
: "${TARGETARCH:?TARGETARCH is required}"
: "${BUILD_JOBS:?BUILD_JOBS is required}"
case "$TARGETARCH" in
    amd64) rust_target=x86_64-unknown-linux-musl ;;
    arm64) rust_target=aarch64-unknown-linux-musl ;;
    *) printf 'Unsupported architecture: %s\n' "$TARGETARCH" >&2; exit 1 ;;
esac
case "$BUILD_JOBS" in
    ''|*[!0-9]*|0) printf 'BUILD_JOBS must be a positive integer\n' >&2; exit 1 ;;
esac
export SOURCE_DATE_EPOCH
export GOOS=linux GOARCH="$TARGETARCH" GOMAXPROCS="$BUILD_JOBS"
export GOFLAGS="$GOFLAGS -p=$BUILD_JOBS"
export CARGO_BUILD_JOBS="$BUILD_JOBS"
export RUSTFLAGS='-C target-feature=+crt-static -C link-arg=-s'

mkdir -p /sources /rootfs/usr/local/bin /rootfs/usr/local/libexec/podman
doc_dir=/rootfs/usr/local/share/doc/podman-static
mkdir -p "$doc_dir/licenses" "$doc_dir/build"
cp /build/sources.lock "$doc_dir/build/"

fetch() {
    component=$1
    repository=$2
    revision=$3
    checksum=$4
    printf 'Downloading %s (%s)\n' "$component" "$revision"
    curl --fail --location --show-error --silent --retry 3 --connect-timeout 20 --max-time 300 \
        "https://codeload.github.com/$repository/tar.gz/$revision" -o "/sources/$component.tar.gz"
    printf '%s  %s\n' "$checksum" "/sources/$component.tar.gz" | sha256sum -c -
    mkdir "/sources/$component"
    tar -xzf "/sources/$component.tar.gz" --strip-components=1 -C "/sources/$component"
    mkdir "$doc_dir/licenses/$component"
    # 保留源码树中的许可证及 NOTICE，路径用于追溯 vendored 依赖
    (cd "/sources/$component" && find . -type f \( -iname 'license*' -o -iname 'copying*' -o -iname 'notice*' \) -print0 > /tmp/podman-license-files)
    (cd "/sources/$component" && tar --null -T /tmp/podman-license-files -cf /tmp/podman-licenses.tar)
    tar -xf /tmp/podman-licenses.tar -C "$doc_dir/licenses/$component"
}

fetch podman podman-container-tools/podman "$PODMAN_REVISION" "$PODMAN_SHA256"
fetch runc opencontainers/runc "v$RUNC_VERSION" "$RUNC_SHA256"
fetch conmon containers/conmon "v$CONMON_VERSION" "$CONMON_SHA256"
fetch catatonit openSUSE/catatonit "v$CATATONIT_VERSION" "$CATATONIT_SHA256"
fetch netavark containers/netavark "v$NETAVARK_VERSION" "$NETAVARK_SHA256"
fetch aardvark-dns containers/aardvark-dns "v$AARDVARK_VERSION" "$AARDVARK_SHA256"
fetch libpathrs cyphar/libpathrs "v$LIBPATHRS_VERSION" "$LIBPATHRS_SHA256"
fetch systemd-headers systemd/systemd "v$SYSTEMD_HEADERS_VERSION" "$SYSTEMD_HEADERS_SHA256"

printf '%s  %s\n' "$AARDVARK_PATCH_SHA256" /build/patches/aardvark-dns-close-range.patch | sha256sum -c -
patch --batch --forward -d /sources/aardvark-dns -p1 < /build/patches/aardvark-dns-close-range.patch
cp /build/patches/aardvark-dns-close-range.patch "$doc_dir/build/"

# systemd 构建标记中的 journal 代码需要头文件，健康检查通过 D-Bus 和 systemd-run 工作
install -d /usr/local/include/systemd
install -m 644 /sources/systemd-headers/src/systemd/*.h /usr/local/include/systemd/

printf 'Building libpathrs\n'
cd /sources/libpathrs
LIBPATHRS_CAPI_BUILDMODE=staticlib cargo rustc --locked --release --target "$rust_target" \
    --features capi --crate-type staticlib -- -C panic=abort
bash ./install.sh --prefix=/usr/local --rust-target="$rust_target" --disable-shared
# musl 静态链接使用 libgcc.a，不引入 libgcc_s.so
sed -i 's/-lgcc_s/-lgcc/g' /usr/local/lib/pkgconfig/pathrs.pc

printf 'Building runc\n'
cd /sources/runc
make static COMMIT="$RUNC_REVISION" EXTRA_FLAGS=-mod=vendor EXTRA_LDFLAGS='-s -w'
install -m 755 runc /rootfs/usr/local/bin/runc

printf 'Building conmon\n'
cd /sources/conmon
make -j "$BUILD_JOBS" bin/conmon GIT_COMMIT="$CONMON_REVISION" DISABLE_SYSTEMD=1 \
    CFLAGS='-std=c99 -Os -Wall -Wextra -Werror -static' LDFLAGS='-static -s'
install -m 755 bin/conmon /rootfs/usr/local/libexec/podman/conmon

printf 'Building catatonit\n'
cd /sources/catatonit
./autogen.sh
CFLAGS=-Os LDFLAGS=-s ./configure
make -j "$BUILD_JOBS"
install -m 755 catatonit /rootfs/usr/local/libexec/podman/catatonit
# 将离线交付的 GPL 程序与其确切构建源一同保留。
install -D -m 644 /sources/catatonit.tar.gz "$doc_dir/source/catatonit-$CATATONIT_VERSION.tar.gz"

printf 'Building Podman with systemd health checks\n'
cd /sources/podman
make bin/podman BUILDTAGS="$PODMAN_BUILD_TAGS" GIT_COMMIT="$PODMAN_REVISION" \
    EXTRA_LDFLAGS='-s -w -linkmode external -extldflags -static'
install -m 755 bin/podman /rootfs/usr/local/bin/podman
make install.systemd BUILDTAGS=systemd DESTDIR=/rootfs PREFIX=/usr/local
install -D -m 644 vendor/go.podman.io/common/pkg/seccomp/seccomp.json /rootfs/usr/share/containers/seccomp.json

printf 'Building netavark\n'
cd /sources/netavark
NETAVARK_DEFAULT_FW=nftables cargo build --locked --release --target "$rust_target" --bin netavark
install -m 755 "target/$rust_target/release/netavark" /rootfs/usr/local/libexec/podman/netavark
make install.systemd DESTDIR=/rootfs PREFIX=/usr/local LIBEXECPODMAN=/usr/local/libexec/podman

printf 'Building aardvark-dns\n'
cd /sources/aardvark-dns
cargo build --locked --release --target "$rust_target" --bin aardvark-dns
install -m 755 "target/$rust_target/release/aardvark-dns" /rootfs/usr/local/libexec/podman/aardvark-dns

cd /build
go version -m /rootfs/usr/local/bin/podman > "$doc_dir/build/podman-go-build.txt"
go version -m /rootfs/usr/local/bin/runc > "$doc_dir/build/runc-go-build.txt"
grep -Eq 'CGO_ENABLED=1$' "$doc_dir/build/podman-go-build.txt"
grep -Eq -- '-tags=.*systemd' "$doc_dir/build/podman-go-build.txt"
grep -Eq -- '-tags=.*libpathrs' "$doc_dir/build/runc-go-build.txt"
{
    printf 'platform=linux/%s\ngo_image=%s\nrust_image=%s\n' "$TARGETARCH" "$GO_IMAGE" "$RUST_IMAGE"
    printf 'podman_build_tags=%s\nsource_date_epoch=%s\n' "$PODMAN_BUILD_TAGS" "$SOURCE_DATE_EPOCH"
    go version
    rustc --version
    cargo --version
    cc --version
} > "$doc_dir/build/toolchain.txt"
apk info -v | sort > "$doc_dir/build/alpine-packages.txt"
