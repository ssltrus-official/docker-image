# Docker Images

本仓库通过 Git submodule 固定上游源码，并使用 GitHub Actions 构建多架构镜像。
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
