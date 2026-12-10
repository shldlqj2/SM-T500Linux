#!/usr/bin/env bash
set -euo pipefail

project=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
overlay=$project/overlay-labwc/etc/skel/.config
profile=${WIFI_PROFILE:-}
sensor_service=iio-sensor-proxy.service
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

if [[ $EUID != 0 || $(dpkg --print-architecture) != arm64 ||
      $(cat /sys/devices/soc0/soc_id) != 444 || $(hostname -s) != sm-t500 ]]; then
    echo 'Run as root on the arm64 SM-T500 (SoC 444).' >&2
    exit 1
fi
exec 9>/run/lock/gta4l-phase5b.lock
flock -n 9

uuid=$(nmcli -g GENERAL.CON-UUID device show wlan0)
if [[ -z $profile ]]; then
    profile=$(nmcli -g connection.id connection show uuid "$uuid")
fi
address=$(nmcli -g IP4.ADDRESS device show wlan0 | head -n 1)
target_address=${STATIC_IP:-$address}
gateway=$(nmcli -g IP4.GATEWAY device show wlan0)
dns=$(nmcli -t -f IP4.DNS device show wlan0 | awk -F: '/^IP4\.DNS\[/ { print $2 }' | paste -sd ' ')
if [[ -z $profile || $(nmcli -g connection.id connection show uuid "$uuid") != "$profile" ||
      -z $target_address || -z $gateway || -z $dns ]]; then
    echo 'Expected active Wi-Fi profile on wlan0 with an IPv4 address, gateway, and DNS.' >&2
    exit 1
fi
nmcli connection modify uuid "$uuid" ipv4.method manual ipv4.addresses "$target_address" \
    ipv4.gateway "$gateway" ipv4.dns "$dns"
nmcli device reapply wlan0
test "$(nmcli -g IP4.ADDRESS device show wlan0 | head -n 1)" = "$target_address"
ping -c1 -W3 1.1.1.1
getent ahostsv4 deb.debian.org

export DEBIAN_FRONTEND=noninteractive INITRD=No
apt-get -o APT::Update::Error-Mode=any update
(
    mount --bind /boot /boot
    trap 'umount /boot' EXIT
    mount -o remount,bind,ro /boot
    apt-get install -y --no-install-recommends \
        firefox-esr fcitx5 fcitx5-hangul fcitx5-frontend-gtk3 fcitx5-frontend-gtk4 \
        fcitx5-frontend-qt5 fcitx5-frontend-qt6 fcitx5-config-qt qt6-wayland \
        pcmanfm gvfs gvfs-backends adwaita-icon-theme mousepad imv pavucontrol \
        nm-connection-editor blueman htop btop \
        meson ninja-build pkg-config gcc git curl bzip2 python3-dev libglib2.0-dev \
        libqmi-glib-dev libmbim-glib-dev libqrtr-glib-dev libprotobuf-c-dev \
        protobuf-c-compiler protobuf-compiler libgudev-1.0-dev libpolkit-gobject-1-dev \
        systemd-dev udev
)

config_files=(labwc/autostart labwc/environment labwc/menu.xml fcitx5/config fcitx5/profile)
getent passwd debian >/dev/null
install -d -m 0755 /etc/skel/.config/{labwc,fcitx5}
runuser -u debian -- mkdir -p /home/debian/.config/{labwc,fcitx5}
for file in "${config_files[@]}"; do
    mode=0644
    if [[ $file == labwc/autostart ]]; then mode=0755; fi
    cp "$overlay/$file" "/etc/skel/.config/$file"
    chmod "$mode" "/etc/skel/.config/$file"
    runuser -u debian -- cp "$overlay/$file" "/home/debian/.config/$file"
    runuser -u debian -- chmod "$mode" "/home/debian/.config/$file"
done

cp -an /etc/greetd/config.toml /etc/greetd/config.toml.phase5b-original
printf '%s\n' '[terminal]' 'vt = 7' '' \
    '[default_session]' 'command = "/usr/bin/tuigreet --time --remember --cmd labwc"' 'user = "_greetd"' '' \
    '[initial_session]' 'command = "labwc"' 'user = "debian"' > /etc/greetd/config.toml
python3 -c 'import tomllib; c = tomllib.load(open("/etc/greetd/config.toml", "rb")); assert c["terminal"]["vt"] == 7 and c["initial_session"] == {"command": "labwc", "user": "debian"}'
systemctl enable greetd.service

systemctl is-active hexagonrpcd-adsp-rootpd.service hexagonrpcd-adsp-sensorspd.service
build_root=/var/tmp/gta4l-phase5b-src
install -d -m 0755 -o root -g root "$build_root"
build=$(mktemp -d "$build_root/build.XXXXXXXX")
echo "Retained build directory: $build"
cd "$build"

fetch() {
    local url=$1 sha256=$2 archive=${1##*/}
    curl --fail --location --silent --show-error --retry 3 "$url" -o "$archive"
    printf '%s  %s\n' "$sha256" "$archive" | sha256sum --check
}

multiarch=$(gcc -print-multiarch)
export PKG_CONFIG_PATH=/usr/local/lib/$multiarch/pkgconfig
if [[ ! -e /usr/local/lib/$multiarch/libssc.so.2 ||
      $(pkg-config --modversion libssc 2>/dev/null) != 0.4.4 ]]; then
    fetch https://deb.debian.org/debian/pool/main/libs/libssc/libssc_0.4.4.orig.tar.gz \
        716d6bd6b34d2d753060c6b54c9a87e34fae75b724c763bf9ef487efa3621587
    tar -xzf libssc_0.4.4.orig.tar.gz
    meson setup libssc-build libssc --prefix=/usr/local --libdir="lib/$multiarch" --wrap-mode=nodownload
    meson compile -C libssc-build -j 4
    meson install -C libssc-build --no-rebuild
fi
ldconfig

fetch https://deb.debian.org/debian/pool/main/i/iio-sensor-proxy/iio-sensor-proxy_3.9.orig.tar.bz2 \
    19a4ae99b1b8af603fc789841025f9747bf445418d69ec7389e75adb6c8186bf
tar -I bzip2 -xf iio-sensor-proxy_3.9.orig.tar.bz2
meson setup proxy-build iio-sensor-proxy-3.9 --prefix=/usr/local --libexecdir=libexec \
    --wrap-mode=nodownload -Dssc-support=enabled
meson compile -C proxy-build -j 4
meson test -C proxy-build --no-rebuild --print-errorlogs
ldd proxy-build/src/iio-sensor-proxy | grep -F "libssc.so.2 => /usr/local/lib/$multiarch/"

install -d -m 0755 /usr/local/{bin,libexec,lib/systemd/system} /etc/dbus-1/system.d
if systemctl is-active --quiet "$sensor_service"; then
    systemctl stop "$sensor_service"
fi
cp proxy-build/src/iio-sensor-proxy /usr/local/libexec/iio-sensor-proxy
cp proxy-build/src/monitor-sensor /usr/local/bin/monitor-sensor
chmod 0755 /usr/local/libexec/iio-sensor-proxy /usr/local/bin/monitor-sensor
cp proxy-build/data/iio-sensor-proxy.service "/usr/local/lib/systemd/system/$sensor_service"
cp proxy-build/data/net.hadess.SensorProxy.conf /etc/dbus-1/system.d/net.hadess.SensorProxy.conf
policy_dir=$(pkg-config --variable=policydir polkit-gobject-1)
cp iio-sensor-proxy-3.9/data/net.hadess.SensorProxy.policy "$policy_dir/"
chmod 0644 "$policy_dir/net.hadess.SensorProxy.policy"
cat > /etc/udev/rules.d/80-iio-sensor-proxy.rules <<'EOF'
# Expose only the SM-T500 ADSP ambient light sensor to iio-sensor-proxy.
ACTION!="remove", SUBSYSTEM=="misc", KERNEL=="fastrpc-adsp", ENV{IIO_SENSOR_PROXY_TYPE}="ssc-light", TAG+="systemd"
EOF
install -d -m 0755 "/etc/systemd/system/$sensor_service.d"
cat > "/etc/systemd/system/$sensor_service.d/phase5b-ssc.conf" <<'EOF'
[Unit]
After=hexagonrpcd-adsp-rootpd.service hexagonrpcd-adsp-sensorspd.service
Requires=hexagonrpcd-adsp-sensorspd.service

[Service]
RestrictAddressFamilies=
RestrictAddressFamilies=AF_UNIX AF_NETLINK AF_QIPCRTR
EOF
systemctl daemon-reload
busctl call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus ReloadConfig
udevadm control --reload-rules
udevadm trigger --action=change --subsystem-match=misc --sysname-match=fastrpc-adsp
udevadm settle
systemctl add-wants multi-user.target "$sensor_service"
systemctl restart "$sensor_service"
systemctl is-enabled "$sensor_service"
systemctl is-active "$sensor_service"

sensor_bus=net.hadess.SensorProxy
sensor_ready() {
    [[ $(busctl --timeout=2s get-property "$sensor_bus" /net/hadess/SensorProxy \
        "$sensor_bus" HasAmbientLight) == 'b true' ]]
}
for attempt in {1..15}; do
    if sensor_ready; then break; fi
    sleep 1
done
if ! sensor_ready; then
    echo 'The ADSP ambient light sensor did not appear on the proxy.' >&2
    exit 1
fi

monitor_status=0
timeout 8 stdbuf -oL /usr/local/bin/monitor-sensor --light > "$build/monitor-light.log" 2>&1 || monitor_status=$?
if [[ $monitor_status != 0 && $monitor_status != 124 ]]; then
    cat "$build/monitor-light.log" >&2
    exit "$monitor_status"
fi
if ! awk '$1 == "Light" && $2 == "changed:" && $3 + 0 > 0 && $4 == "(lux)" {
    print
    if (++samples == 3) exit
}
END { exit(samples == 0) }' "$build/monitor-light.log"; then
    echo 'No positive lux sample arrived during the light test.' >&2
    cat "$build/monitor-light.log" >&2
    exit 1
fi
