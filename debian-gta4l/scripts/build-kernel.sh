#!/usr/bin/env bash
# From the project root: wsl -d <wsl-distro> -u root -- bash debian-gta4l/scripts/build-kernel.sh
set -euo pipefail

config_only=0
case "${1-}" in
    '') ;;
    --config-only) config_only=1 ;;
    *)
        printf 'Usage: %s [--config-only]\n' "$0" >&2
        exit 2
        ;;
esac

repo_root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
upstream="$repo_root/linux-gta4l"
kernel_ref=${KERNEL_REF:-origin/gta4l-7.2-clean}
base_config="$repo_root/pmaports-gta4l/linux-postmarketos-qcom-sm6115/config-postmarketos-qcom-sm6115.aarch64"
fragment="$repo_root/debian-gta4l/kernel/debian-gta4l.fragment"
patch_dir="$repo_root/debian-gta4l/kernel/patches"
resolved_config="$repo_root/debian-gta4l/kernel/config-debian-gta4l-7.2.aarch64"
publish="$repo_root/debian-gta4l/out/kernel"
build_root=${SM_T500_BUILD_ROOT:-/root/sm-t500-build}
cross=${CROSS_COMPILE:-aarch64-linux-gnu-}
dtb=sm6115-samsung-gta4l.dtb
boot_partition_bytes=100663296
export LC_ALL=C

mkdir -p "$build_root"
build_root=$(realpath "$build_root")
source_tree="$build_root/linux-gta4l"
output="$build_root/linux-out"
if [[ $(findmnt -n -o FSTYPE -T "$build_root") != ext4 ]]; then
    printf 'Select a native WSL ext4 directory with SM_T500_BUILD_ROOT.\n' >&2
    exit 1
fi

if [[ ! -r "$base_config" ]]; then
    printf 'Missing base kernel config: %s\n' "$base_config" >&2
    exit 1
fi
if [[ ! -r "$fragment" ]]; then
    printf 'Missing kernel config fragment: %s\n' "$fragment" >&2
    exit 1
fi

# Serialize config, patch application, compilation, and publication.
exec 9>"$build_root/kernel.lock"
flock 9

commit=$(git -C "$upstream" rev-parse --verify "${kernel_ref}^{commit}")

# Archive committed source into native WSL ext4 so the Windows repo stays clean.
if [[ -r "$source_tree/.source-commit" ]]; then
    if [[ $(<"$source_tree/.source-commit") != "$commit" ]]; then
        printf 'Use a different SM_T500_BUILD_ROOT for kernel commit %s (found %s).\n' \
            "$commit" "$(<"$source_tree/.source-commit")" >&2
        exit 1
    fi
else
    mkdir -p "$source_tree"
    git -C "$upstream" archive "$commit" | tar -xf - -C "$source_tree"
    printf '%s\n' "$commit" > "$source_tree/.source-commit"
fi

# Apply optional patches cleanly and idempotently inside the ext4 build tree.
applied_patches=()
if [[ -d "$patch_dir" ]]; then
    shopt -s nullglob
    for p in "$patch_dir"/*.patch; do
        pname=$(basename "$p")
        if patch -d "$source_tree" -p1 --reverse --dry-run --silent < "$p" >/dev/null 2>&1; then
            printf 'Patch already applied: %s\n' "$pname"
        else
            printf 'Applying patch: %s\n' "$pname"
            patch -d "$source_tree" -p1 --forward < "$p"
        fi
        applied_patches+=("$pname")
    done
    shopt -u nullglob
fi

export SOURCE_DATE_EPOCH
SOURCE_DATE_EPOCH=$(git -C "$upstream" show -s --format=%ct "$commit")
export KBUILD_BUILD_USER=debian
export KBUILD_BUILD_HOST=gta4l
compiler=$("${cross}gcc" --version | sed -n '1p')
jobs=$(nproc)

mkdir -p "$output" "$publish" "$(dirname "$resolved_config")"
make_args=(-C "$source_tree" "O=$output" ARCH=arm64 "CROSS_COMPILE=$cross")

{
    tr -d '\r' < "$base_config" > "$output/.config"
    ARCH=arm64 CROSS_COMPILE="$cross" \
        "$source_tree/scripts/kconfig/merge_config.sh" -m -O "$output" \
        "$output/.config" "$fragment"
    make "${make_args[@]}" olddefconfig
} 2>&1 | tee "$output/config.log"

cp "$output/.config" "$resolved_config"

if (( config_only == 1 )); then
    printf 'Config merged and resolved to %s\n' "$resolved_config"
    exit 0
fi

{
    make "${make_args[@]}" -j"$jobs" Image.gz "qcom/$dtb" modules
} 2>&1 | tee "$output/build.log"

krel=$(<"$output/include/config/kernel.release")
image_gz="$output/arch/arm64/boot/Image.gz"
compiled_dtb="$output/arch/arm64/boot/dts/qcom/$dtb"
mod_stage="$output/mod-stage-$(date -u +%Y%m%dT%H%M%SZ)-$$"
modules_tar="$output/modules.tar.gz"

mkdir -p "$mod_stage"
make "${make_args[@]}" INSTALL_MOD_PATH="$mod_stage" INSTALL_MOD_STRIP=1 modules_install \
    2>&1 | tee "$output/modules-install.log"

tar --sort=name \
    --mtime="@$SOURCE_DATE_EPOCH" \
    --owner=0 --group=0 --numeric-owner \
    --exclude='*/build' \
    --exclude='*/source' \
    -cf - -C "$mod_stage" "lib/modules/$krel" \
    | gzip -9 -n > "$modules_tar"

# Sanity verification before publishing
gzip -t "$image_gz"
gzip -t "$modules_tar"
fdtget -t s "$compiled_dtb" / compatible
if tar -tzf "$modules_tar" | grep -E '(^|/)(build|source)$' >/dev/null; then
    printf 'ERROR: modules.tar.gz unexpectedly contains build/source symlinks.\n' >&2
    exit 1
fi

image_bytes=$(wc -c < "$image_gz")
if (( image_bytes >= boot_partition_bytes )); then
    printf 'ERROR: Image.gz (%s bytes) exceeds 96 MiB boot partition (%s bytes).\n' \
        "$image_bytes" "$boot_partition_bytes" >&2
    exit 1
fi

cp "$image_gz" "$publish/Image.gz"
cp "$compiled_dtb" "$publish/$dtb"
cp "$modules_tar" "$publish/modules.tar.gz"
printf '%s\n' "$krel" > "$publish/kernel.release"

(
    cd "$publish"
    printf 'Kernel source ref = %s\n' "$kernel_ref"
    printf 'Kernel source commit = %s\n' "$commit"
    printf 'Kernel release = %s\n' "$krel"
    printf 'Cross-compiler = %s\n' "$compiler"
    printf 'Base config = pmaports-gta4l/linux-postmarketos-qcom-sm6115/config-postmarketos-qcom-sm6115.aarch64\n'
    printf 'Config fragment = debian-gta4l/kernel/debian-gta4l.fragment\n'
    printf 'Resolved config = debian-gta4l/kernel/config-debian-gta4l-7.2.aarch64\n'
    if (( ${#applied_patches[@]} > 0 )); then
        printf 'Applied patches = %s\n' "${applied_patches[*]}"
    else
        printf 'Applied patches = none\n'
    fi
    printf 'Parallel jobs = %s\n' "$jobs"
    printf 'Build log = %s\n' "$output/build.log"
    printf 'Boot partition budget = %s bytes (96 MiB); Image.gz uses %s bytes (%.2f%%, %s bytes headroom for U-Boot + initramfs + DTB)\n' \
        "$boot_partition_bytes" "$image_bytes" \
        "$(awk -v a="$image_bytes" -v b="$boot_partition_bytes" 'BEGIN { printf "%.2f", (a * 100.0) / b }')" \
        "$(( boot_partition_bytes - image_bytes ))"
    printf '\nBytes and filename\n'
    wc -c Image.gz "$dtb" modules.tar.gz kernel.release | sed '/ total$/d'
    printf '\nSHA256 and filename\n'
    sha256sum Image.gz "$dtb" modules.tar.gz kernel.release
) | tee "$publish/build-info.txt"
