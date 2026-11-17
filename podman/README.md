# Podman 静态离线包

从上游源码编译 Podman 6.2.0 及其运行组件，导出 Linux amd64、arm64 的静态离线包。支持范围是使用 systemd、cgroup v2、原生 OverlayFS 的 rootful 主机，部署前需验证目标系统。

## 文件与构建输入

| 文件            | 用途                                                            |
| --------------- | --------------------------------------------------------------- |
| `Dockerfile`    | Alpine + musl 编译环境、`builder` 编译阶段和 `scratch` 制品阶段 |
| `sources.lock`  | 上游版本、提交、源码归档 SHA-256、Podman 构建标记和归档时间     |
| `compile.sh`    | 下载校验、编译与构建记录，不运行生成的 Podman 或容器            |
| `package.sh`    | 打包、解包复核、生成校验值                                      |
| `verify-elf.sh` | 检查最终归档中六个程序的 ELF 架构、动态解释器和共享库依赖       |
| `build.sh`      | 本地和 CI 可共用的 Buildx 导出入口，逐架构构建以控制内存占用    |
| `config/`       | `/usr/share/containers/` 的发行默认配置                         |
| `patches/`      | aardvark-dns 2.1.0 的上游 musl `close_range` 修复               |

编译镜像使用 Docker Hub 官方 `golang:1.27-alpine3.24` 和 `rust:1.99-alpine3.24`，Dockerfile 固定两者的多架构索引摘要。每个平台在自己的 musl 环境内编译；amd64 不启用 AVX 等额外 CPU 指令要求。`APK_MIRROR` 默认使用 Alpine 官方 CDN。

| 组件               | 版本  | 说明                                                                                   |
| ------------------ | ----- | -------------------------------------------------------------------------------------- |
| Podman             | 6.2.0 | `CGO_ENABLED=1`、`systemd`、seccomp、SELinux、AppArmor、纯 Go OpenPGP；关闭 btrfs 驱动 |
| runc               | 1.5.2 | 默认 OCI 运行时，保留上游 seccomp 和 libpathrs 构建标记                                |
| libpathrs          | 0.2.6 | musl 静态库，链接到 runc                                                               |
| conmon             | 2.2.1 | 静态编译；不启用 journald 日志支持                                                     |
| catatonit          | 0.2.1 | 静态容器 init，负责转发信号和回收子进程                                                |
| netavark           | 2.1.0 | nftables 网络后端，保留上游 Cargo.lock                                                 |
| aardvark-dns       | 2.1.0 | 保留上游 Cargo.lock，应用上游提交 `9e73fd8ddde844d755f3f992ca9cd7bb0502d87e`           |
| systemd 公开头文件 | 260   | 仅供 Podman 编译，不链接或分发 libsystemd                                              |

Podman 6 本机引擎需要 SQLite，保留 CGO 并将驱动自带的 SQLite C 源码编入程序。客户机无需 Go、GCC、SQLite、musl 或对应开发库。

源码归档和补丁均校验 SHA-256；Go 使用 vendored 依赖，Rust 使用 `--locked`。APK 安装的软件包版本会写入构建记录，但当前未使用 APK 历史快照，因此尚不保证不同日期全量重建得到相同字节。升级基础镜像、源码或补丁时，应显式更新对应锁定值并重新验收。

## GitHub Actions

打开 [Build Podman static packages](https://github.com/ssltrus-official/docker-image/actions/workflows/podman.yml)，选择 **Run workflow**。Linux amd64 使用 `ubuntu-24.04`，arm64 使用 `ubuntu-24.04-arm`；两者都通过 `podman/build.sh` 原生构建。

在对应运行详情的 **Artifacts** 下载各架构的 ZIP。解开 ZIP 后，先校验 `.tar.gz` 的 SHA-256；联网时可用 GitHub CLI 核验该文件的构建来源。以下以 amd64 为例：

```sh
sha256sum -c podman-6.2.0-linux-amd64.tar.gz.sha256
gh attestation verify podman-6.2.0-linux-amd64.tar.gz \
  --repo ssltrus-official/docker-image \
  --signer-workflow ssltrus-official/docker-image/.github/workflows/podman.yml
```

该工作流需要访问公开的 Docker Hub、Alpine、GitHub 和 crates.io；不需要配置私有 Registry、代理或额外 Secrets。制品保存在工作流运行中，保留期限由 GitHub 仓库设置决定。

## 本地导出制品

需要 Docker、Buildx，以及支持目标架构的 BuildKit。原生双架构构建节点或已配置的 QEMU 均可；脚本不会注册 QEMU、登录 Registry 或推送镜像。

在仓库根目录执行：

```sh
sh podman/build.sh --progress=plain
```

默认输出到 `podman/dist/linux_amd64/` 和 `podman/dist/linux_arm64/`。每个平台包含：

```text
podman-6.2.0-linux-<arch>.tar.gz
podman-6.2.0-linux-<arch>.tar.gz.sha256
elf-check.txt
sources.lock
toolchain.txt
alpine-packages.txt
```

归档内为可复制到主机根目录的文件树：程序位于 `/usr/local/bin/`，helper 位于 `/usr/local/libexec/podman/`，systemd 单元位于 `/usr/local/lib/systemd/`，发行配置位于 `/usr/share/containers/`。`/usr/local/share/doc/podman-static/` 保留源码及工具链记录、文件校验值和许可证，`source/` 包含构建 catatonit 所用的源码归档。

归档外的 `.sha256` 校验压缩包；归档内的 `build/files.sha256` 校验解压后的普通文件。打包时会从最终压缩包重新解包并检查校验值及 ELF，不执行这些目标程序。

可覆盖的平台、输出目录及单个编译任务并行度：

```sh
PLATFORMS=linux/amd64 OUTPUT_DIR=/tmp/podman-artifacts BUILD_JOBS=2 \
  sh podman/build.sh --progress=plain
```

脚本将额外参数传给 `docker buildx build`，可追加 `--no-cache`、`--builder` 或 `--build-arg APK_MIRROR=...`。需要代理时可传入本地环境中的值，BuildKit 默认不会将这些预定义代理参数写入镜像历史：

```sh
sh podman/build.sh \
  --build-arg HTTP_PROXY \
  --build-arg HTTPS_PROXY
```

使用 `docker-container` 等支持多平台导出的构建驱动时，也可以直接使用多平台 local exporter；默认脚本逐平台执行，可用于 Docker 自带驱动：

```sh
docker buildx build \
  --file podman/Dockerfile \
  --target artifact \
  --platform linux/amd64,linux/arm64 \
  --output type=local,dest=podman/dist \
  podman
```

若需先保存为承载制品的本地镜像，单平台构建后用 `docker create`、`docker cp` 导出，无需启动容器：

```sh
docker buildx build --platform linux/amd64 --load \
  --file podman/Dockerfile --tag podman-artifact:6.2.0-amd64 podman
container_id=$(docker create --platform linux/amd64 podman-artifact:6.2.0-amd64 /unused)
docker cp "$container_id:/podman-6.2.0-linux-amd64.tar.gz" ./
docker cp "$container_id:/podman-6.2.0-linux-amd64.tar.gz.sha256" ./
docker rm "$container_id"
```

`artifact` 阶段承载归档和校验文件，`builder` 阶段可用于排查编译环境。

## 宿主机依赖与配置

静态链接消除最终 ELF 的动态解释器与 `DT_NEEDED` 依赖，内核、外部命令和配置仍由宿主机提供：

- 相同 CPU 架构的 Linux，systemd 作为 PID 1，cgroup v2 和可用的 D-Bus；主机提供 `systemd-run`、`systemctl`。自动健康检查通过宿主机的 systemd 定时器执行。
- 内核支持 namespaces、seccomp、cgroup v2、OverlayFS、veth、bridge、NAT 和 nftables；安装提供 `nft` 的 nftables 软件包。使用 XFS 时须满足 OverlayFS 的 `d_type` 要求。
- 主机提供标准挂载工具和 CA 信任库。访问 TLS Registry 时使用主机 CA 配置，本包不复制构建容器的信任库。
- SELinux enforcing 主机需要适用的 `container-selinux` 策略、文件标签和挂载标签；AppArmor 主机需要适用的工具和策略。静态编译不替代宿主机安全策略验收。

发行配置默认使用 runc、netavark、nftables、`k8s-file` 容器日志和 `file` 事件日志。Podman 的 `systemd` 构建标记包含使用 `dlopen` 读取 journal 的代码；静态 musl 不支持该用法，因此本包不支持 journald 日志读取。健康检查调度保留 `systemd` 支持，不能为规避 journal 依赖去掉该标记。

默认镜像签名策略采用 `insecureAcceptAnything`，即不强制镜像签名；这不关闭 HTTPS 证书校验。生产策略可在 `/etc/containers/policy.json` 覆盖。镜像引用应使用完整 Registry 路径，未配置短名称搜索仓库。

`/etc/containers/` 的主机配置优先于发行配置。安装前需检查是否已有 Podman 及其配置，避免混用系统包的 helper、日志驱动或数据目录。归档不会写 `/etc`、启动服务或修改内核参数；本任务不提供自动安装、升级或卸载操作。

发行配置将容器 init 指向随包交付的 `/usr/local/libexec/podman/catatonit`，供 `podman run --init` 或设置了 `init: true` 的 Compose 服务使用。

本包未交付 rootless 所需的 `pasta`、`newuidmap`、`newgidmap` 和 rootlessport，也未交付 Quadlet 或 fuse-overlayfs。首版不承诺这些能力，也不支持 cgroup v1、CNI 或 iptables 后端。

Compose 可使用官方独立二进制，通过 `DOCKER_HOST=unix:///run/podman/podman.sock` 访问 Podman API。Compose 和宿主机的 systemd 工具不包含在归档中，构建流程不启用 socket。

## 验收边界

编译与 ELF 校验不等于运行兼容性验收。两个架构都需在真实 systemd 主机上使用最终归档，验证 SQLite 状态库、离线镜像导入、网络 DNS、端口映射、卷、Compose 5.6.1 的 `init: true` 和 `up --wait`，以及由真实定时器触发的 `starting → healthy → unhealthy → healthy` 转换。

首批建议使用 Debian 13、Ubuntu 24.04 和 SELinux enforcing 的 RHEL 9；更旧系统需要独立核对内核、cgroup v2 与 systemd。
