#!/usr/bin/env bash
# Build a Trixie arm64 rootfs, initramfs and flashable images on WSL2 native ext4.
set -euo pipefail
umask 022
export LC_ALL=C

if [[ $# != 0 && $# != 2 || $EUID != 0 ]]; then
    printf 'Usage (as root in WSL2 Ubuntu): %s [ROOTFS INITRD]\n' "$0" >&2
    exit 2
fi

project=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
kernel="$project/out/kernel"
uboot="$project/out/uboot"
output="$project/out/images"
build_base=/root/sm-t500-build
release=$(tr -d '\r\n' < "$kernel/kernel.release")
initrd_name="initrd.img-$release"
boot_limit=$((96 * 1024 * 1024))
root_fstab_entry='PARTLABEL=userdata / ext4 defaults,noatime,lazytime,commit=5,errors=remount-ro 0 1'
artifacts=(boot.img gta4l-debian-boot.tar userdata.img gta4l-debian-full.tar "$initrd_name")
enabled=(
    systemd-networkd.service NetworkManager.service ssh.service rmtfs.service
    tqftpserv.service bluetooth.service gta4l-usb-gadget.service
    gta4l-resize-rootfs.service gta4l-firmware-import.service
    gta4l-battery-count.service gta4l-bootmac.service zramswap.service fstrim.timer
)
disabled=(qrtr-ns.service systemd-networkd-wait-online.service ssh.socket)

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

[[ -f "$output/build-info.txt" ]] || fail 'The DTBO audit report is required before publishing.'
for artifact in "${artifacts[@]}"; do
    [[ ! -e "$output/$artifact" && ! -L "$output/$artifact" ]] || fail "Output already exists: $output/$artifact"
done
[[ $(findmnt -T "$build_base" -no FSTYPE) == ext4 ]] ||
    fail 'Use a rootfs and image staging directory on WSL2 native ext4.'
stamp=$(date -u +%Y%m%dT%H%M%SZ)
stage=$(mktemp -d "$build_base/images-$stamp-XXXXXX")
export TMPDIR="$stage"
printf 'Image staging and validation logs are in %s\n' "$stage"

if [[ $# == 0 ]]; then
    rootfs=$(mktemp -d "$build_base/rootfs-trixie-$stamp-XXXXXX")
    chmod 0755 "$rootfs"
    printf 'Building the Debian rootfs in %s\n' "$rootfs"
    keyring=${DEBIAN_ARCHIVE_KEYRING:-$build_base/trixie/keyring/usr/share/keyrings/debian-archive-keyring.gpg}
    mirror=http://deb.debian.org/debian
    [[ -r "$keyring" ]] || fail 'Set DEBIAN_ARCHIVE_KEYRING to the verified Debian archive keyring.'
    packages=(
        systemd systemd-sysv udev dbus ca-certificates debian-archive-keyring locales tzdata sudo openssh-server
        kmod initramfs-tools zram-tools earlyoom e2fsprogs parted mtools util-linux iproute2
        iputils-ping curl nano less procps python3 usbutils pciutils i2c-tools evtest
        v4l-utils rfkill iw network-manager dnsmasq-base wpasupplicant bluez rmtfs tqftpserv qrtr-tools
        firmware-qcom-soc firmware-atheros pipewire pipewire-pulse pipewire-alsa wireplumber
        libspa-0.2-bluetooth alsa-utils alsa-ucm-conf mesa-vulkan-drivers libgl1-mesa-dri
        libegl-mesa0 libgles2 libegl1 mesa-utils vulkan-tools
    )
    package_list=$(IFS=,; printf '%s' "${packages[*]}")
    # Feed the suite explicitly so older Ubuntu mmdebstrap uses our verified
    # keyring without inserting its stock, pre-Trixie Signed-By path.
    mmdebstrap --mode=root --architectures=arm64 --variant=minbase \
        --components='main contrib non-free-firmware' --keyring="$keyring" \
        --include="$package_list" trixie "$rootfs" \
        "deb $mirror trixie main contrib non-free-firmware" 2>&1 | tee "$stage/mmdebstrap.log"

    cat > "$rootfs/etc/apt/sources.list" <<EOF
deb $mirror trixie main contrib non-free-firmware
deb $mirror trixie-updates main contrib non-free-firmware
deb http://deb.debian.org/debian-security trixie-security main contrib non-free-firmware
EOF
    printf 'sm-t500\n' > "$rootfs/etc/hostname"
    cat > "$rootfs/etc/hosts" <<'EOF'
127.0.0.1 localhost
127.0.1.1 sm-t500
::1 localhost ip6-localhost ip6-loopback
EOF
    printf '%s\n' "$root_fstab_entry" > "$rootfs/etc/fstab"
    printf 'Asia/Seoul\n' > "$rootfs/etc/timezone"
    if [[ -e "$rootfs/etc/localtime" || -L "$rootfs/etc/localtime" ]]; then
        mv -- "$rootfs/etc/localtime" "$stage/bootstrap-localtime"
    fi
    ln -s /usr/share/zoneinfo/Asia/Seoul "$rootfs/etc/localtime"
    printf 'en_US.UTF-8 UTF-8\nko_KR.UTF-8 UTF-8\n' > "$rootfs/etc/locale.gen"
    chroot "$rootfs" locale-gen
    chroot "$rootfs" update-locale LANG=en_US.UTF-8
    for group in render input bluetooth; do
        chroot "$rootfs" groupadd --force --system "$group"
    done

    # Seed both overlays before useradd copies /etc/skel into the new home.
    python3 - "$rootfs" "$project/overlay" "$project/overlay-labwc" <<'PY'
import sys
from pathlib import Path

root, *sources = map(Path, sys.argv[1:])
for source in sources:
    for path in sorted(source.rglob("*")):
        relative = path.relative_to(source)
        target = root / relative
        if path.is_dir():
            target.mkdir(parents=True, exist_ok=True)
            continue
        target.write_bytes(path.read_bytes().replace(b"\r\n", b"\n"))
        executable = relative.parts[:3] in (
            ("usr", "local", "bin"),
            ("usr", "local", "sbin"),
            ("usr", "local", "libexec"),
        ) or relative.as_posix() == "etc/skel/.config/labwc/autostart"
        target.chmod(0o755 if executable else 0o644)
PY
    chmod 0755 -- "$rootfs/usr/local/bin/gta4l-charge" "$rootfs/usr/local/bin/gta4l-status"

    chroot "$rootfs" useradd -m -s /bin/bash -G sudo,video,render,audio,input,plugdev,netdev,bluetooth debian
    printf 'root:debian\ndebian:debian\n' | chroot "$rootfs" chpasswd

    mkdir -p -- "$rootfs/etc/ssh/sshd_config.d" "$rootfs/etc/docker" "$rootfs/run/sshd"
    printf 'PermitRootLogin no\nPasswordAuthentication yes\n' > "$rootfs/etc/ssh/sshd_config.d/00-gta4l.conf"
    chroot "$rootfs" ssh-keygen -A
    chroot "$rootfs" sshd -t
    shopt -s nullglob
    ssh_keys=()
    if [[ -n ${WINDOWS_SSH_DIR:-} ]]; then
        ssh_keys=("$WINDOWS_SSH_DIR"/id_*.pub)
    fi
    shopt -u nullglob
    if (( ${#ssh_keys[@]} )); then
        mkdir -m 0700 -- "$rootfs/home/debian/.ssh"
        for key in "${ssh_keys[@]}"; do
            awk '{ sub(/\r$/, ""); if (NF) print }' "$key"
        done > "$rootfs/home/debian/.ssh/authorized_keys"
        chmod 0600 "$rootfs/home/debian/.ssh/authorized_keys"
        chroot "$rootfs" chown -R debian:debian /home/debian/.ssh
    fi
    printf '%s\n' '{"log-driver":"json-file","log-opts":{"max-size":"10m","max-file":"3"}}' > "$rootfs/etc/docker/daemon.json"

    # The modules archive starts at lib/modules; extract into the real /usr/lib.
    tar -xzf "$kernel/modules.tar.gz" -C "$rootfs/usr/lib" --strip-components=1
    chroot "$rootfs" depmod -a "$release"
    mkdir -p -- "$rootfs/usr/lib/firmware"
    cp -r -- "$project/firmware/lib/firmware/." "$rootfs/usr/lib/firmware/"
    while IFS= read -r -d '' firmware; do
        chmod 0644 "$rootfs/usr/lib/firmware/${firmware#./}"
    done < <(cd "$project/firmware/lib/firmware" && find . -type f -print0)

    # Enable from Debian and board presets, then explicitly enforce the rescue units.
    systemctl --root="$rootfs" preset-all --preset-mode=enable-only
    systemctl --root="$rootfs" enable "${enabled[@]}"
    for unit in gta4l-perf.service gta4l-mglru.service earlyoom.service gta4l-charge-guard.service gta4l-charge-guard.timer; do
        [[ $(systemctl --root="$rootfs" is-enabled "$unit") == enabled ]] || fail "$unit must be enabled by the board preset"
    done
    for unit in "${disabled[@]}"; do
        while IFS= read -r -d '' link; do
            saved="$stage/bootstrap-service-links/${link#"$rootfs"/}"
            mkdir -p -- "$(dirname -- "$saved")"
            mv -- "$link" "$saved"
        done < <(find "$rootfs/etc/systemd/system" -type l -name "$unit" -print0)
        if [[ "$unit" != ssh.socket ]]; then
            ln -s /dev/null "$rootfs/etc/systemd/system/$unit"
        fi
    done

    cp -- "$project/initramfs/initramfs.conf" "$rootfs/etc/initramfs-tools/initramfs.conf"
    cp -- "$project/initramfs/modules" "$rootfs/etc/initramfs-tools/modules"
    install -m 0644 "$project/kernel/config-debian-gta4l-7.2.aarch64" "$rootfs/boot/config-$release"
    # Use a scratch directory inside the fresh chroot for all initramfs temporary files.
    mkdir -m 0700 -- "$rootfs/var/tmp/gta4l-initramfs"
    chroot "$rootfs" env TMPDIR=/var/tmp/gta4l-initramfs update-initramfs -c -k "$release"
    mv -- "$rootfs/var/tmp/gta4l-initramfs" "$stage/initramfs-scratch"
    initrd="$rootfs/boot/$initrd_name"
else
    rootfs=$(realpath -e -- "$1")
    initrd=$(realpath -e -- "$2")
fi

[[ $(findmnt -T "$rootfs" -no FSTYPE) == ext4 ]] || fail 'Expected a rootfs on native ext4.'
[[ $(readlink "$rootfs/lib") == usr/lib ]] || fail 'Expected a usr-merged rootfs.'
[[ -f "$initrd" && -s "$initrd" ]] || fail 'A nonempty Debian initramfs is required.'
grep -Fxq 'VERSION_CODENAME=trixie' "$rootfs/usr/lib/os-release" || fail 'Expected Debian Trixie.'
[[ $(chroot "$rootfs" dpkg --print-architecture) == arm64 ]] || fail 'Expected arm64 userspace.'
grep -Fxq -- "$root_fstab_entry" "$rootfs/etc/fstab" ||
    fail 'Expected the userdata root entry in fstab.'
[[ $(find "$rootfs/usr/lib/modules/$release" -type f -name '*.ko' -printf . | wc -c) == 279 ]] ||
    fail 'Expected exactly 279 uncompressed kernel modules.'
for firmware in Himax_firmware_lide_hsd.bin fs1801.fsm; do
    [[ $(stat -c %a -- "$rootfs/usr/lib/firmware/$firmware") == 644 ]] || fail "Bad mode on $firmware"
done
for script in gta4l-charge gta4l-status; do
    [[ $(stat -c %a -- "$rootfs/usr/local/bin/$script") == 755 ]] || fail "Bad mode on $script"
done
for unit in gta4l-charge-guard.service gta4l-charge-guard.timer; do
    state=$(systemctl --root="$rootfs" is-enabled "$unit" || true)
    [[ "$state" == enabled ]] || fail "$unit must be enabled by the board preset, found $state"
done
[[ $(find "$rootfs/usr/lib/firmware/qcom/sm6115/Samsung/gta4l" -type f -perm 0644 -printf . | wc -c) -ge 150 ]] ||
    fail 'Missing Samsung device firmware.'

service_log="$stage/services.txt"
for unit in "${enabled[@]}"; do
    state=$(systemctl --root="$rootfs" is-enabled "$unit" || true)
    [[ "$state" == enabled ]] || fail "$unit must be enabled, found $state"
    printf '%s %s\n' "$unit" "$state" >> "$service_log"
done
for unit in "${disabled[@]}"; do
    state=$(systemctl --root="$rootfs" is-enabled "$unit" || true)
    [[ "$state" == disabled || "$state" == masked ]] || fail "$unit must be disabled, found $state"
    printf '%s %s\n' "$unit" "$state" >> "$service_log"
done

if [[ "$initrd" == "$rootfs/"* ]]; then
    chroot "$rootfs" lsinitramfs "${initrd#"$rootfs"}" > "$stage/initramfs-files.txt"
else
    qemu-aarch64-static -L "$rootfs" "$rootfs/usr/bin/unmkinitramfs" --list -- "$initrd" > "$stage/initramfs-files.txt"
fi
for required in blkid systemd-udevd 60-persistent-storage.rules e2fsck fsck.ext4; do
    grep -Eq "/${required//./\\.}$" "$stage/initramfs-files.txt" || fail "Initramfs is missing $required"
done
grep -Fxq scripts/functions "$stage/initramfs-files.txt" || fail 'Initramfs lacks scripts/functions.'
grep -nF 'PARTLABEL=' "$rootfs/usr/share/initramfs-tools/scripts/functions" > "$stage/partlabel.txt"

cp -- "$initrd" "$stage/$initrd_name"
cmdline='root=PARTLABEL=userdata rw rootwait console=ttyMSM0,115200 earlycon=qcom_geni,0x4a90000 console=tty0 loglevel=8 clk_ignore_unused pd_ignore_unused'
python3 "$project/scripts/build-bootimg.py" \
    --kernel "$kernel/Image.gz" --initramfs "$stage/$initrd_name" \
    --dtb "$kernel/sm6115-samsung-gta4l.dtb" --uboot "$uboot/u-boot-nodtb.bin.gz" \
    --uboot-dtb "$uboot/sm6115-samsung-gta4l.dtb" --cmdline "$cmdline" \
    --out "$stage/boot.img" --odin-tar "$stage/gta4l-debian-boot.tar"

python3 - "$stage" "$boot_limit" <<'PY'
import struct
import sys
from pathlib import Path

stage = Path(sys.argv[1])
with (stage / "boot.img").open("rb") as image:
    size = image.seek(0, 2)
    image.seek(0)
    header = image.read(1660)
    kernel_size, _, ramdisk_size = struct.unpack_from("<III", header, 8)
    page, version = struct.unpack_from("<II", header, 36)
    if header[:8] != b"ANDROID!" or (page, version) != (4096, 2):
        raise SystemExit("Invalid Android boot v2 header")
    offset = page + (kernel_size + page - 1) // page * page
    if size > int(sys.argv[2]) or offset + ramdisk_size > size:
        raise SystemExit("Invalid boot image size")
    image.seek(offset)
    fit = image.read(ramdisk_size)
if struct.unpack_from(">II", fit) != (0xD00DFEED, ramdisk_size):
    raise SystemExit("Android ramdisk slot does not contain the expected FIT")
(stage / "linux.itb").write_bytes(fit)
print(f"boot.img: {size:,} / {int(sys.argv[2]):,} bytes")
PY
fit="$stage/linux.itb"
mkimage -l "$fit" > "$stage/fit-info.txt"
[[ $(fdtget "$fit" /configurations default) == conf-1 ]] || fail 'Unexpected FIT configuration.'
payloads=("$kernel/Image.gz" "$stage/$initrd_name" "$kernel/sm6115-samsung-gta4l.dtb")
roles=(kernel ramdisk fdt)
for index in "${!roles[@]}"; do
    role=${roles[index]}
    image="$role-1"
    [[ $(fdtget "$fit" /configurations/conf-1 "$role") == "$image" ]] || fail "Missing FIT $image"
    dumpimage -T flat_dt -p "$index" -o "$stage/$image" "$fit"
    cmp -- "$stage/$image" "${payloads[index]}"
    hash_node="/images/$image/hash-1"
    [[ $(fdtget "$fit" "$hash_node" algo) == sha256 ]] || fail "Unexpected hash algorithm for $image"
    read -ra hash_bytes <<< "$(fdtget -t bx "$fit" "$hash_node" value)"
    printf -v expected '%02x' "${hash_bytes[@]/#/0x}"
    actual=$(sha256sum "$stage/$image")
    [[ "$expected" == "${actual%% *}" ]] || fail "Invalid FIT hash for $image"
done

raw="$stage/userdata.raw.img"
root_bytes=$(du -sx --apparent-size --block-size=1 "$rootfs" | cut -f1)
# Account for ext4 metadata and ensure at least 600 MiB of available blocks.
blocks=$(((root_bytes + 768 * 1024 * 1024 + 4095) / 4096))
mke2fs -q -t ext4 -m 0 -b 4096 -L debian-gta4l -d "$rootfs" "$raw" "$blocks"
e2fsck -fn "$raw" > "$stage/e2fsck.txt" 2>&1
free_blocks=$(tune2fs -l "$raw" | awk '/^Free blocks:/ {print $3}')
(( free_blocks * 4096 >= 600 * 1024 * 1024 )) || fail 'Root filesystem has less than 600 MiB free.'
img2simg "$raw" "$stage/userdata.img" 4096
python3 - "$stage/userdata.img" "$blocks" > "$stage/sparse.txt" <<'PY'
import struct
import sys
from pathlib import Path

path = Path(sys.argv[1])
with path.open("rb") as image:
    magic, major, minor, header, chunk_header, block, blocks, chunks, _ = struct.unpack(
        "<IHHHHIIII", image.read(28)
    )
if (magic, major, minor, header, chunk_header, block, blocks) != (
    0xED26FF3A, 1, 0, 28, 12, 4096, int(sys.argv[2])
):
    raise SystemExit("Invalid userdata Android sparse header")
print(f"Android sparse magic 0x{magic:08X}, {chunks} chunks, {path.stat().st_size} bytes")
print(f"Expanded size {blocks * block} bytes")
PY
simg2img "$stage/userdata.img" "$stage/userdata.roundtrip.img"
cmp -- "$raw" "$stage/userdata.roundtrip.img"
tar --format=ustar --owner=0 --group=0 --numeric-owner -C "$stage" \
    -cf "$stage/gta4l-debian-full.tar" boot.img userdata.img
[[ $(tar -tf "$stage/gta4l-debian-boot.tar") == boot.img ]] || fail 'Unexpected boot-only archive members.'
[[ $(tar -tf "$stage/gta4l-debian-full.tar") == $'boot.img\nuserdata.img' ]] || fail 'Unexpected full archive members.'
tar -xOf "$stage/gta4l-debian-boot.tar" boot.img | cmp -- "$stage/boot.img" -
for member in boot.img userdata.img; do
    tar -xOf "$stage/gta4l-debian-full.tar" "$member" | cmp -- "$stage/$member" -
done

{
    printf '\nVerified image build\n\n'
    printf 'Build workspace %s\n' "$stage"
    printf 'Boot partition %s / %s bytes\n' "$(stat -c %s "$stage/boot.img")" "$boot_limit"
    printf 'Root filesystem available bytes %s\n' "$((free_blocks * 4096))"
    printf 'Change both Debian passwords after bring-up. The initial value is debian.\n\n'
    (cd "$stage" && stat -c '%s %n' -- "${artifacts[@]}" && sha256sum -- "${artifacts[@]}" && file -- "${artifacts[@]}")
    printf '\nFIT hash checks passed for kernel-1, ramdisk-1 and fdt-1.\n'
    printf 'Ext4 check exited 0 and sparse expansion matched the raw image.\n\n'
    cat "$stage/fit-info.txt" "$stage/e2fsck.txt" "$stage/sparse.txt" "$service_log" "$stage/partlabel.txt"
} > "$stage/verification.txt"

set -o noclobber
for artifact in "${artifacts[@]}"; do
    cat "$stage/$artifact" > "$output/$artifact"
    cmp -- "$stage/$artifact" "$output/$artifact"
done
cat "$stage/verification.txt" >> "$output/build-info.txt"
