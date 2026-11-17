# Docker Images

本仓库固定上游源码版本，并使用 GitHub Actions 构建多架构镜像和离线包。
项目地址是 <https://github.com/ssltrus-official/docker-image>。

## Fluent Bit

`fluent-bit` submodule 固定为 `v5.0.9`，对应 commit：

```text
a1e05fc1f703fe0ab0373578896f395a04a7eeb5
```

在 GitHub Actions 页面手动运行 `Build Fluent Bit image` workflow。构建成功后发布：

```text
ghcr.io/ssltrus-official/fluent-bit:5.0.9
ghcr.io/ssltrus-official/fluent-bit:5.0.9-amd64
ghcr.io/ssltrus-official/fluent-bit:5.0.9-arm64
```

amd64 镜像的 jemalloc 按 4 KiB 页构建，arm64 镜像按 64 KiB 页构建。ARM64 镜像可运行在使用 4 KiB、16 KiB 或 64 KiB 基础页的 Linux 内核上。

## Podman

在 GitHub Actions 页面手动运行 `Build Podman static packages`。Linux amd64 和 arm64 各自使用同架构的 GitHub runner 编译，成功后可从运行详情的 Artifacts 下载离线包、SHA-256 校验文件和构建记录。每个 `.tar.gz` 都有 GitHub 构建来源证明。

参见 [Podman 构建说明](podman/README.md)，了解本地构建、制品校验和宿主机要求。
