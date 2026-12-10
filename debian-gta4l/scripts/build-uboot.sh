#!/usr/bin/env bash
# From the project root: wsl -d <wsl-distro> -- bash debian-gta4l/scripts/build-uboot.sh
set -euo pipefail

if (( $# > 0 )); then
    printf 'Usage: %s\n' "$0" >&2
    exit 2
fi
repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
upstream="$repo_root/u-boot-gta4l"
publish="$repo_root/debian-gta4l/out/uboot"
build_root=${SM_T500_BUILD_ROOT:-/root/sm-t500-build}
cross=${CROSS_COMPILE:-aarch64-linux-gnu-}
dtb=sm6115-samsung-gta4l.dtb
export LC_ALL=C

mkdir -p "$build_root"
build_root=$(realpath "$build_root")
source_tree="$build_root/u-boot-gta4l"
output="$build_root/uboot-out"
if [[ $(findmnt -n -o FSTYPE -T "$build_root") != ext4 ]]; then
    printf 'Select a native WSL ext4 directory with SM_T500_BUILD_ROOT.\n' >&2
    exit 1
fi

# Serialize config, compilation and artifact publication for this workspace.
exec 9>"$build_root/uboot.lock"
flock 9
commit=$(git -C "$upstream" rev-parse HEAD)
# Archive the committed source so Windows checkout metadata and local edits
# cannot affect the build.
if [[ -r "$source_tree/.source-commit" ]]; then
    if [[ $(<"$source_tree/.source-commit") != "$commit" ]]; then
        printf 'Use a different SM_T500_BUILD_ROOT for U-Boot commit %s.\n' "$commit" >&2
        exit 1
    fi
else
    mkdir -p "$source_tree"
    git -C "$upstream" archive "$commit" | tar -xf - -C "$source_tree"
    printf '%s\n' "$commit" > "$source_tree/.source-commit"
fi

export SOURCE_DATE_EPOCH
SOURCE_DATE_EPOCH=$(git -C "$upstream" show -s --format=%ct "$commit")
compiler=$("${cross}gcc" --version | sed -n '1p')
jobs=$(nproc)
mkdir -p "$output" "$publish"
make_args=(-C "$source_tree" "O=$output" ARCH=arm "CROSS_COMPILE=$cross")
{
    make "${make_args[@]}" qcom_defconfig
    "$source_tree/scripts/config" --file "$output/.config" -d TOOLS_MKEFICAPSULE
    make "${make_args[@]}" olddefconfig
    make "${make_args[@]}" -j"$jobs"
} 2>&1 | tee "$output/build.log"

compiled_dtb="$output/dts/upstream/src/arm64/qcom/$dtb"
gzip -9 -n -c "$output/u-boot-nodtb.bin" > "$output/u-boot-nodtb.bin.gz"
gzip -t "$output/u-boot-nodtb.bin.gz"
fdtget -t s "$compiled_dtb" / compatible
cp "$output/u-boot-nodtb.bin.gz" "$compiled_dtb" "$publish/"
cp "$output/.config" "$publish/u-boot.config"

(
    cd "$publish"
    printf 'U-Boot source commit = %s\n' "$commit"
    printf 'Cross-compiler = %s\n' "$compiler"
    printf 'Configuration = ARCH=arm CROSS_COMPILE=%s qcom_defconfig, TOOLS_MKEFICAPSULE disabled\n' "$cross"
    printf 'Parallel jobs = %s\n' "$jobs"
    printf 'Build log = %s\n' "$output/build.log"
    printf '\nBytes and filename\n'
    wc -c u-boot-nodtb.bin.gz "$dtb" u-boot.config | sed '/ total$/d'
    printf '\nSHA256 and filename\n'
    sha256sum u-boot-nodtb.bin.gz "$dtb" u-boot.config
) | tee "$publish/build-info.txt"
