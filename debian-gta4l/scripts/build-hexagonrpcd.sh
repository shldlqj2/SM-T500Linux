#!/usr/bin/env bash
# Run in WSL2 Ubuntu with Meson >= 1.1, Ninja and the arm64 cross-toolchain.
set -euo pipefail
export LC_ALL=C

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
work=${SM_T500_BUILD_ROOT:-/root/sm-t500-build}/userspace
publish=$repo/debian-gta4l/out/userspace
src=$work/hexagonrpc
build=$work/hexagonrpc-build-aarch64
cross=${CROSS_COMPILE:-aarch64-linux-gnu-}
meson=${MESON:-meson}
commit=da7a3742ab8d5273a281b70ee11f16fb2cb6a690
archive=$work/hexagonrpc-$commit.tar.gz
patch=$repo/pmaports-gta4l/hexagonrpcd-gta4l/0001-rpcd-serve-sns_reg_version-next-to-the-sensor-registry.patch

mkdir -p "$work" "$src" "$publish"
exec 9>"$work/hexagonrpc.lock"
flock 9
if [[ ! -s $archive ]]; then
    curl -fL "https://codeload.github.com/linux-msm/hexagonrpc/tar.gz/$commit" -o "$archive"
fi
printf '%s  %s\n' \
    866ffde3110d3744cd6ea0dd4b965e640e293e21a77cd3767ba770515ed09dda11667d70f806d4fedad283d7e38671c2d455b6c612b7225a038930d3eac5bc2c \
    "$archive" | sha512sum --check
patch_sha=$(tr -d '\r' < "$patch" | sha512sum)
if [[ ${patch_sha%% *} != 450b482bc894bf3358a3b684ac8de327f068580c020cb0beed273b3f2e7b84351fa954b250cc9aebfba9da71f9ee95d0c7bdcb6ae23f4145131994dc25dfc262 ]]; then
    printf 'Unexpected gta4l patch checksum: %s\n' "$patch" >&2
    exit 1
fi

if [[ ! -f $src/.gta4l-patched ]]; then
    tar -xzf "$archive" --strip-components=1 -C "$src"
    tr -d '\r' < "$patch" | patch --directory "$src" -p1 --no-backup-if-mismatch
    python3 - "$src/libhexagonrpc/meson.build" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
data = path.read_text()
assert "libhexagonrpc = shared_library(" in data
assert "  soversion : api_version,\n" in data
path.write_text(data.replace("libhexagonrpc = shared_library(", "libhexagonrpc = static_library(")
                    .replace("  soversion : api_version,\n", ""))
PY
    printf '%s\n' "$commit" > "$src/.gta4l-patched"
fi

# Jammy's cross libc headers predate fastrpc_invoke_args.attr. Use the
# Debian 13 Linux UAPI for FastRPC and keep Jammy's glibc sysroot.
headers=$work/fast-rpc-uapi
if [[ ! -s $headers/misc/fastrpc.h ]]; then
    package=linux-libc-dev-arm64-cross_6.12.38-1cross1_all.deb
    if [[ ! -s $work/$package ]]; then
        curl -fL "https://deb.debian.org/debian/pool/main/c/cross-toolchain-base/$package" -o "$work/$package"
    fi
    printf '%s  %s\n' fd77c13fedf057038732ef1c4fc06edd753d08092fd5f92c4629551f1f69870f \
        "$work/$package" | sha256sum --check
    mkdir -p "$headers/misc"
    dpkg-deb --fsys-tarfile "$work/$package" |
        tar -xOf - ./usr/aarch64-linux-gnu/include/misc/fastrpc.h > "$headers/misc/fastrpc.h"
fi

crossfile=$work/hexagonrpc-aarch64.ini
if [[ ! -f $crossfile ]]; then
    cat > "$crossfile" <<EOF
[binaries]
c = '${cross}gcc'
ar = '${cross}ar'
strip = '${cross}strip'

[host_machine]
system = 'linux'
cpu_family = 'aarch64'
cpu = 'aarch64'
endian = 'little'

[properties]
needs_exe_wrapper = true
EOF
fi
if ! grep -Fxq "c = '${cross}gcc'" "$crossfile"; then
    printf 'Set a fresh SM_T500_BUILD_ROOT to switch toolchains.\n' >&2
    exit 1
fi
if [[ ! -f $build/build.ninja ]]; then
    "$meson" setup --cross-file "$crossfile" --buildtype=release --wrap-mode=nodownload \
        "-Dc_args=['-I$headers']" "$build" "$src"
fi
"$meson" compile -C "$build" hexagonrpcd 2>&1 | tee "$work/hexagonrpc-build.log"

daemon=$build/hexagonrpcd/hexagonrpcd
readelf=${cross}readelf
"$readelf" -hW "$daemon" | grep -E 'Machine:[[:space:]]+AArch64$'
needed=$("$readelf" -dW "$daemon" | grep '(NEEDED)')
if [[ $needed == *libhexagonrpc* ]]; then
    printf 'Unexpected dependency on shared libhexagonrpc\n' >&2
    exit 1
fi
install -m755 "$daemon" "$publish/hexagonrpcd-gta4l"
(
    cd "$publish"
    printf 'Source: https://github.com/linux-msm/hexagonrpc/tree/%s\n' "$commit"
    printf 'Patch: %s\n' "$(basename "$patch")"
    printf 'Compiler: %s\n' "$("${cross}gcc" --version | sed -n '1p')"
    printf 'Meson: %s\n' "$("$meson" --version)"
    printf 'FastRPC UAPI: Debian linux-libc-dev-arm64-cross 6.12.38-1cross1\n'
    printf 'Build log: %s\n' "$work/hexagonrpc-build.log"
    printf 'libhexagonrpc is statically linked.\n'
    file hexagonrpcd-gta4l
    wc -c hexagonrpcd-gta4l
    sha256sum hexagonrpcd-gta4l
    printf '\nDynamic dependencies\n%s\n' "$needed"
    printf '\nSymbol version requirements\n'
    "$readelf" -VW hexagonrpcd-gta4l
) | tee "$publish/build-info.txt"
