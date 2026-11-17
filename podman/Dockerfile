ARG GO_IMAGE=docker.io/library/golang:1.27-alpine3.24@sha256:70bd7ddea8b6cbe5d6943cde279d6b67feb10cc924fb9100d1d8757c1575b280
ARG RUST_IMAGE=docker.io/library/rust:1.99-alpine3.24@sha256:44819b27be4c97b0e4d7203bd2e02c4820f97700211b6a37fb4c246a2de59383

FROM ${RUST_IMAGE} AS rust-toolchain

FROM ${GO_IMAGE} AS builder
ARG GO_IMAGE
ARG RUST_IMAGE
ARG TARGETARCH
ARG BUILD_JOBS=2
ARG APK_MIRROR=https://dl-cdn.alpinelinux.org/alpine

COPY --from=rust-toolchain /usr/local/cargo /usr/local/cargo
COPY --from=rust-toolchain /usr/local/rustup /usr/local/rustup

ENV CARGO_HOME=/usr/local/cargo \
    RUSTUP_HOME=/usr/local/rustup \
    PATH=/usr/local/cargo/bin:${PATH} \
    CGO_ENABLED=1 \
    GOTOOLCHAIN=local \
    GOFLAGS="-mod=vendor -trimpath" \
    PKG_CONFIG=/usr/local/bin/pkg-config-static

RUN sed -i "s|https://dl-cdn.alpinelinux.org/alpine|${APK_MIRROR}|g" /etc/apk/repositories \
    && apk add --no-cache \
      autoconf automake bash binutils build-base ca-certificates coreutils curl git \
      glib-dev glib-static libseccomp-dev libseccomp-static \
      libtool linux-headers patch pcre2-static pkgconf protoc tar \
    && printf '#!/bin/sh\nexec pkgconf --static "$@"\n' > /usr/local/bin/pkg-config-static \
    && chmod 755 /usr/local/bin/pkg-config-static

WORKDIR /build
COPY sources.lock compile.sh verify-elf.sh ./
COPY patches/ ./patches/
RUN --mount=type=cache,target=/root/.cache/go-build,id=podman-go-${TARGETARCH} \
    --mount=type=cache,target=/usr/local/cargo/registry,id=podman-cargo-${TARGETARCH} \
    sh ./compile.sh

COPY config/ /rootfs/
COPY README.md /rootfs/usr/local/share/doc/podman-static/README.md
COPY package.sh ./
RUN sh ./package.sh

FROM scratch AS artifact
COPY --from=builder /out/ /
