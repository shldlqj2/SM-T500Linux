#!/usr/bin/env bash
# Run as root on the SM-T500 with the Phase 5 overlays and artifacts beside scripts/.
set -euo pipefail
export LC_ALL=C

project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
sensor_path=usr/share/qcom/sm6115/Samsung/gta4l
rpc_binary=$project/out/userspace/hexagonrpcd-gta4l
rpc_root=hexagonrpcd-adsp-rootpd.service
rpc_sensors=hexagonrpcd-adsp-sensorspd.service
sleep_unit=gta4l-sensors-sleep.service
sensor_guard=/etc/systemd/system/$rpc_sensors.d/90-phase5-stability.conf

if [[ $EUID != 0 || $(uname -m) != aarch64 ||
      $(cat /sys/devices/soc0/soc_id) != 444 ||
      $(findmnt -n -o SOURCE --mountpoint /) != /dev/mmcblk0p80 ]]; then
    echo "Run as root on the SoC 444 SM-T500 with Debian on userdata." >&2
    exit 1
fi
test "$(cat "$project/firmware/$sensor_path/socinfo/soc_id")" = 444
test -s "$project/firmware/$sensor_path/sensors/sns_reg_version"
test -s "$project/firmware/$sensor_path/sensors/sns_reg.conf"
test -d "$project/firmware/$sensor_path/sensors/registry"
printf '%s  %s\n' bfa7186fb18da7e56b080cf50836b2d424dbd8a10e43912f811b5d754b2e98a2 "$rpc_binary" |
    sha256sum --check

exec 9>/run/lock/gta4l-phase5.lock
flock 9

install_text() {
    local mode=$1 source=$2 target=$3
    shift 3
    if [[ ! -e $target ]] || ! cmp -s <(sed 's/\r$//' "$source") "$target"; then
        install -d -m 0755 "${target%/*}"
        sed 's/\r$//' "$source" > "$target"
    fi
    chmod "$mode" "$target"
    if (( $# )); then
        chown debian:debian "$target"
    fi
}

install_text 0644 "$project/overlay/etc/sysctl.d/91-gta4l-printk.conf" /etc/sysctl.d/91-gta4l-printk.conf
install_text 0755 "$project/overlay/usr/local/sbin/gta4l-resize-rootfs" /usr/local/sbin/gta4l-resize-rootfs
sysctl --system

export DEBIAN_FRONTEND=noninteractive
apt-get update
packages=(
    labwc waybar foot wvkbd fuzzel swaybg swayidle swaylock wl-clipboard grim slurp
    brightnessctl brightness-udev wlr-randr greetd tuigreet fonts-noto-core fonts-noto-cjk
    gstreamer1.0-plugins-good gstreamer1.0-plugins-bad mpv seatd dbus-user-session
    xdg-desktop-portal-wlr pipewire-audio rtkit upower mesa-utils v4l-utils
    docker.io docker-cli
)
if apt-cache show docker-compose >/dev/null 2>&1; then
    packages+=(docker-compose)
fi
# Keep APT's initramfs trigger away from /boot, including when dependencies activate it.
install -d -m 0755 /run/gta4l-phase5
printf 'update_initramfs=no\n' > /run/gta4l-phase5/no-initramfs.conf
unshare --mount --propagation private bash -euc '
    mount --bind /boot /boot
    mount -o remount,bind,ro /boot
    if [[ -f /etc/initramfs-tools/update-initramfs.conf ]]; then
        mount --bind /run/gta4l-phase5/no-initramfs.conf /etc/initramfs-tools/update-initramfs.conf
    fi
    apt-get install -y --no-install-recommends "$@"
' bash "${packages[@]}"

desktop=$project/overlay-labwc/etc/skel/.config
install -d -m 0755 -o debian -g debian /home/debian/.config
while IFS= read -r -d '' source; do
    relative=${source#"$desktop/"}
    mode=0644
    if [[ $relative == labwc/autostart ]]; then
        mode=0755
    fi
    install_text "$mode" "$source" "/etc/skel/.config/$relative"
    install -d -m 0755 -o debian -g debian "/home/debian/.config/${relative%/*}"
    install_text "$mode" "$source" "/home/debian/.config/$relative" -o debian -g debian
done < <(find "$desktop" -type f -print0)
udevadm trigger --subsystem-match=backlight

for greeter in _greetd greeter; do
    if getent passwd "$greeter" >/dev/null; then
        break
    fi
done
getent passwd "$greeter" >/dev/null
install -d -m 0755 -o "$greeter" -g "$(id -gn "$greeter")" /var/cache/tuigreet
greetd_config=$(printf '[terminal]\nvt = 1\n\n[default_session]\ncommand = "/usr/bin/tuigreet --time --remember --cmd labwc"\nuser = "%s"' "$greeter")
greetd_changed=0
if ! cmp -s <(printf '%s\n' "$greetd_config") /etc/greetd/config.toml; then
    printf '%s\n' "$greetd_config" > /etc/greetd/config.toml
    greetd_changed=1
fi
install -d -m 0755 /etc/systemd/system/greetd.service.d
printf '[Unit]\nAfter=getty@tty1.service\nConflicts=getty@tty1.service\n' > /etc/systemd/system/greetd.service.d/10-gta4l-vt.conf
systemctl mask --now getty@tty1.service
systemctl daemon-reload
systemctl enable greetd.service
if (( greetd_changed )); then
    systemctl restart greetd.service
else
    systemctl start greetd.service
fi

usermod -aG docker debian
install -d -m 0755 /etc/docker
docker_config_before=$(sha256sum /etc/docker/daemon.json 2>/dev/null || true)
python3 - /etc/docker/daemon.json <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
old = path.read_text() if path.exists() else "{}"
config = json.loads(old)
config["log-driver"] = "json-file"
config.setdefault("log-opts", {}).update({"max-size": "10m", "max-file": "3"})
config["storage-driver"] = "overlay2"
options = config.setdefault("exec-opts", [])
options[:] = [option for option in options if not option.startswith("native.cgroupdriver=")]
options.append("native.cgroupdriver=systemd")
if config != json.loads(old):
    path.write_text(json.dumps(config, indent=2) + "\n")
PY
systemctl enable docker.service
if [[ $docker_config_before != "$(sha256sum /etc/docker/daemon.json)" ]]; then
    systemctl restart docker.service
else
    systemctl start docker.service
fi

install -D -m 0755 "$rpc_binary" /usr/local/bin/hexagonrpcd-gta4l
while IFS= read -r -d '' source; do
    install -D -m 0644 "$source" "/$sensor_path/${source#"$project/firmware/$sensor_path/"}"
done < <(find "$project/firmware/$sensor_path" -type f -print0)
find "/$sensor_path" -type d -exec chmod 0755 {} +

sensor_overlay=$project/overlay-sensors
while IFS= read -r -d '' source; do
    relative=${source#"$sensor_overlay/"}
    mode=0644
    if [[ $relative == usr/local/libexec/* ]]; then
        mode=0755
    fi
    install_text "$mode" "$source" "/$relative"
done < <(find "$sensor_overlay" -type f -print0)

modprobe fastrpc
systemd-sysusers /etc/sysusers.d/gta4l-fastrpc.conf
udevadm control --reload
udevadm trigger --sysname-match=fastrpc-adsp --action=change
udevadm settle
systemctl daemon-reload
if [[ -e $sensor_guard ]]; then
    echo "Sensor startup is blocked by $sensor_guard after a prior failed ADSP check." >&2
    exit 1
fi

for remoteproc in /sys/class/remoteproc/remoteproc*; do
    if [[ $(cat "$remoteproc/name") == adsp ]]; then
        break
    fi
done
test "$(cat "$remoteproc/name")" = adsp
test "$(cat "$remoteproc/state")" = running
kernel_cursor=$(journalctl -k -n 1 --show-cursor --no-pager | sed -n 's/^-- cursor: //p')
test -n "$kernel_cursor"

# Enable sensor startup at boot after the daemons pass the audio and ADSP checks.
sensor_start_ok=0
if systemctl start "$rpc_root" "$rpc_sensors"; then
    sensor_start_ok=1
fi
sleep 5
kernel_log=$(journalctl -k --after-cursor="$kernel_cursor" --no-pager)
printf '%s\n' "$kernel_log" | grep -iE 'adsp|remoteproc|fastrpc|crash' || true
dmesg | grep -iE 'adsp|remoteproc|fastrpc|crash' | tail -n 40 || true
playback=$(aplay -l 2>&1 || true)
printf '%s\n' "$playback"
if (( ! sensor_start_ok )) ||
   ! systemctl is-active --quiet "$rpc_root" ||
   ! systemctl is-active --quiet "$rpc_sensors" ||
   [[ $(systemctl show -p NRestarts --value "$rpc_root") != 0 ||
      $(systemctl show -p NRestarts --value "$rpc_sensors") != 0 ||
      $(cat "$remoteproc/state") != running ||
      $playback != *Samsung-Galaxy-Tab-A7* ]] ||
   grep -qiE 'adsp.*(crash|fatal|watchdog|recover|stopped)|(crash|fatal|watchdog|recover).*adsp|Detected crash' <<< "$kernel_log"; then
    systemctl stop "$rpc_sensors"
    # A previously installed boot-time link can remain while the condition blocks starts.
    install -d -m 0755 "${sensor_guard%/*}"
    printf '[Unit]\nConditionPathExists=!%s\n' "$sensor_guard" > "$sensor_guard"
    systemctl daemon-reload
    journalctl -u "$rpc_root" -u "$rpc_sensors" -n 60 --no-pager
    echo "ADSP check failed. Sensor process stopped and future starts are blocked." >&2
    exit 1
fi
systemctl enable "$rpc_root" "$rpc_sensors" "$sleep_unit"
systemctl --no-pager status greetd.service docker.service "$rpc_root" "$rpc_sensors"
