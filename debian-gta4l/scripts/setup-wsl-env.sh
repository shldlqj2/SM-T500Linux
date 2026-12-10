#!/usr/bin/env bash
# From the project root: wsl -d <wsl-distro> -- bash debian-gta4l/scripts/setup-wsl-env.sh
set -euo pipefail

case "${1-}" in
    ''|--skip-package-install) ;;
    *) printf 'Usage: %s [--skip-package-install]\n' "$0" >&2; exit 2 ;;
esac
if (( EUID != 0 )); then
    printf 'Run this script as root in WSL2 Ubuntu.\n' >&2
    exit 1
fi

build_root=${SM_T500_BUILD_ROOT:-/root/sm-t500-build}
mkdir -p "$build_root"
build_root=$(realpath "$build_root")
export LC_ALL=C

if [[ ${1-} != --skip-package-install ]]; then
    export DEBIAN_FRONTEND=noninteractive
    apt-get -o APT::Get::List-Cleanup=false update
    apt-get -y --no-remove -o APT::Keep-Downloaded-Packages=true install \
        gcc-aarch64-linux-gnu g++-aarch64-linux-gnu binutils-aarch64-linux-gnu \
        build-essential make bison flex bc libssl-dev libgnutls28-dev uuid-dev \
        device-tree-compiler python3 python3-pip u-boot-tools cpio zstd xz-utils \
        lz4 gzip tar git curl wget ca-certificates pkg-config libelf-dev \
        libncurses-dev dwarves kmod meson ninja-build mmdebstrap debootstrap \
        qemu-user-static binfmt-support e2fsprogs parted dosfstools mtools \
        android-sdk-libsparse-utils debian-archive-keyring arch-test
fi

dpkg-query -W gcc-11-aarch64-linux-gnu mmdebstrap debootstrap qemu-user-static \
    android-sdk-libsparse-utils u-boot-tools device-tree-compiler meson debian-archive-keyring
aarch64-linux-gnu-gcc --version | sed -n '1p'
mmdebstrap --version
debootstrap --version
qemu-aarch64-static --version | sed -n '1p'
mkimage -V
dtc --version
meson --version

# On Jammy, systemd-binfmt clears existing registrations during startup.
# Run the package's registration service after it so QEMU survives WSL restarts.
if [[ -d /run/systemd/system ]]; then
    binfmt_dropin=/etc/systemd/system/binfmt-support.service.d/after-systemd-binfmt.conf
    mkdir -p "$(dirname "$binfmt_dropin")"
    if ! cmp -s "$binfmt_dropin" <(printf '%s\n' '[Unit]' 'After=systemd-binfmt.service'); then
        printf '%s\n' '[Unit]' 'After=systemd-binfmt.service' > "$binfmt_dropin"
        systemctl daemon-reload
    fi
fi

# Run a static AArch64 ELF directly to exercise the kernel binfmt registration.
probe="$build_root/qemu-aarch64-probe"
printf '%s\n' 'int main(void) { return 0; }' |
    aarch64-linux-gnu-gcc -pipe -static -x c - -o "$probe"
if ! "$probe"; then
    update-binfmts --enable qemu-aarch64
fi
update-binfmts --display qemu-aarch64
"$probe"
printf 'AArch64 binfmt execution passed.\n'

mirror=http://deb.debian.org/debian
trixie="$build_root/trixie"
mkdir -p "$trixie"
curl --fail --silent --show-error --location \
    --output "$trixie/InRelease" "$mirror/dists/trixie/InRelease"
keyring=/usr/share/keyrings/debian-archive-keyring.gpg
if ! gpgv --keyring "$keyring" "$trixie/InRelease"; then
    # Debian's published SHA256 for the Trixie keyring package (2025.1).
    # https://packages.debian.org/trixie/all/debian-archive-keyring/download
    package=debian-archive-keyring_2025.1_all.deb
    sha256=9ea7778e443144ca490668737a8ab22dd3e748bb99e805e22ec055abeb3c7fac
    curl --fail --silent --show-error --location --output "$trixie/$package" \
        "https://deb.debian.org/debian/pool/main/d/debian-archive-keyring/$package"
    (cd "$trixie" && printf '%s  %s\n' "$sha256" "$package" | sha256sum --check)
    dpkg-deb --extract "$trixie/$package" "$trixie/keyring"
    keyring="$trixie/keyring/usr/share/keyrings/debian-archive-keyring.gpg"
    gpgv --keyring "$keyring" "$trixie/InRelease"
fi
if [[ -r /usr/share/debootstrap/scripts/trixie ]]; then
    printf 'debootstrap provides the trixie suite script.\n'
else
    printf 'debootstrap is missing the trixie suite script. Use mmdebstrap.\n'
fi

# Jammy's apt sandbox cannot traverse /root to open this Signed-By keyring.
# The simulation overrides the sandbox user and still authenticates metadata.
printf 'Trixie archive keyring = %s\n' "$keyring"
mmdebstrap --simulate --mode=root --variant=minbase --architectures=arm64 \
    --aptopt='APT::Sandbox::User "root"' \
    trixie "$trixie/simulated-rootfs.tar" "deb [signed-by=$keyring] $mirror trixie main"
