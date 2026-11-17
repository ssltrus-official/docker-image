#!/bin/sh
set -eu

script_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
platforms=${PLATFORMS:-linux/amd64,linux/arm64}
output_dir=${OUTPUT_DIR:-$script_dir/dist}
build_jobs=${BUILD_JOBS:-2}

case "$platforms" in
    linux/amd64|linux/arm64|linux/amd64,linux/arm64) ;;
    *) printf 'PLATFORMS must be linux/amd64, linux/arm64 or linux/amd64,linux/arm64\n' >&2; exit 1 ;;
esac
case "$build_jobs" in
    ''|*[!0-9]*|0) printf 'BUILD_JOBS must be a positive integer\n' >&2; exit 1 ;;
esac

# 逐架构编译以控制内存占用；各平台目录与 BuildKit 多平台导出格式一致
for platform in $(printf '%s' "$platforms" | tr ',' ' '); do
    platform_dir=$(printf '%s' "$platform" | tr '/' '_')
    docker buildx build --pull --file "$script_dir/Dockerfile" --target artifact \
        --platform "$platform" --build-arg "BUILD_JOBS=$build_jobs" \
        --output "type=local,dest=$output_dir/$platform_dir" "$@" "$script_dir"
done
