# SM-T500 Phase 5B live verification

Verified on 2026-12-06 over SSH as `debian` on `<TABLET_IP>`. The tablet is a Samsung Galaxy Tab A7 (`gta4lwifi`, SoC ID 444) running Debian 13.8 Trixie arm64 and Linux `7.2.0-debian-gta4l`.

## Network and login

| Check | Live result |
| --- | --- |
| NetworkManager Wi-Fi profile | `<WIFI_SSID>`, `ipv4.method=manual` on `wlan0` |
| Address and default gateway | `<TABLET_IP>/24`, via `<GATEWAY_IP>` |
| DNS servers | `<DNS_1>`, `<DNS_2>`, in the original order |
| Connectivity | Reapplied the profile in place and opened fresh SSH sessions. One ICMP reply from `1.1.1.1` in 5.72 ms with zero packet loss. `getent ahostsv4 deb.debian.org` returned `146.75.50.132`. |
| greetd | TOML parsed successfully. VT 7, initial session `labwc` as `debian`, default session `/usr/bin/tuigreet --time --remember --cmd labwc` as `_greetd`. Service enabled. |

The installer changed only the named Wi-Fi profile. The tablet clock initially read 2026-04-13 UTC and APT rejected the newer Debian repository signatures. I set the tablet clock from the workstation before rerunning a signed `apt-get update`.

The active desktop session stayed open during installation. I did not reboot the tablet or exercise the greetd logout flow. The existing `rc.xml` retains the Himax matrix `-1 0 1 0 -1 1`, mapping to `DSI-1`, and mouse emulation. Live `wlr-randr` reported transform `90` and scale `1.500000`.

## Desktop and Hangul

| Component | Installed versions |
| --- | --- |
| Firefox ESR | `153.8.0esr-1~deb13u1` |
| Fcitx5, Hangul, configuration UI | `5.1.12-2`, `5.1.6-1`, `5.1.8-1` |
| Fcitx5 GTK3 and GTK4 frontends | `5.1.3-3` |
| Fcitx5 Qt5 and Qt6 frontends | `5.1.9-1+b1` |
| PCManFM, GVfs, GVfs backends | `1.4.0-1`, `1.57.2-2+deb13u1` for both GVfs packages |
| Adwaita icons, Mousepad, imv | `48.1-1`, `0.6.3-1`, `4.5.0-1+b5` |
| Pavucontrol, NetworkManager editor, Blueman | `6.1-1`, `1.36.0-3`, `2.4.4-1` |
| htop, btop | `3.4.1-5`, `1.3.2-0.1` |

Labwc now starts `fcitx5 -d` and exports `MOZ_ENABLE_WAYLAND=1`, `XMODIFIERS=@im=fcitx`, `QT_IM_MODULE=fcitx`, and `GTK_IM_MODULE=wayland`. I started Fcitx5 in the existing Wayland session and reloaded the Labwc menu. `pgrep -a -x fcitx5` showed `7628 fcitx5 -d`. The log confirmed loading `waylandim` and `hangul`. D-Bus reported the group members `keyboard-us` and `hangul`, and `fcitx5-remote` activation and deactivation switched between them. Both the user and skeleton configs contain `Ctrl+Space`, `Hangul`, and `Alt_R` as trigger keys. Physical key presses were not tested.

A test Firefox window connected to the Wayland compositor, bound `zwp_text_input_manager_v3`, and opened `/dev/dri/renderD128`. In the same session, the Wayland EGL renderer identified itself as Freedreno FD610. Labwc's menu contains the requested desktop apps, brightness controls with a minimum of `45`, logout, reboot, and power off.

## ADSP ambient light and audio

- Built libssc 0.4.4 and iio-sensor-proxy 3.9 natively on Trixie arm64. The installer checks both upstream source archives against pinned SHA-256 values. Meson built the proxy with `-Dssc-support=enabled`, and both proxy tests passed. `ldd` resolved `libssc.so.2` to `/usr/local/lib/aarch64-linux-gnu/libssc.so.2`. [libssc source archive](https://deb.debian.org/debian/pool/main/libs/libssc/) · [iio-sensor-proxy source archive](https://deb.debian.org/debian/pool/main/i/iio-sensor-proxy/)
- `iio-sensor-proxy.service` is enabled and active. The systemd drop-in restricts sockets to `AF_UNIX AF_NETLINK AF_QIPCRTR` and orders startup after the Phase 5 ADSP FastRPC units. The udev rule assigns only `ssc-light` to `fastrpc-adsp`. The proxy reported `HasAmbientLight=true`, `HasAccelerometer=false`, and `HasCompass=false`. Auto-rotation stayed disabled.
- The upstream PolicyKit action permits claims from the active local seat. I used root over SSH for the eight-second test. The initial value was zero before the first event, then the hardware sent repeated readings:

  ```text
  === Has ambient light sensor (value: 0.000000, unit: lux)
      Light changed: 249.000000 (lux)
      Light changed: 250.000000 (lux)
      Light changed: 248.000000 (lux)
  ```

  The installer waits for `HasAmbientLight` before running its eight-second check, then requires a positive lux event. I reran this check immediately after restarting the installed service and recorded 248, 250, and 248 lux.

- Both ADSP FastRPC services stayed active with zero restarts. The ADSP remote processor reported `running`. The kernel journal and `dmesg` contained zero matching ADSP crash, fatal, or DSP watchdog events. `aplay -l` still listed both Samsung-Galaxy-Tab-A7 playback devices, `MultiMedia1` and `MultiMedia2`. PipeWire reported the built-in speakers as its default output and played and drained a one-second silent stereo PCM stream.
- `gta4l-sensors-sleep.service` is enabled and ordered before `sleep.target`. Its installed helper records and stops the active proxy and both FastRPC services before sleep, then restores them on resume. Suspend and resume were not exercised.

## Boot protection and retained artifacts

APT installation ran with a read-only bind mount on `/boot` and `INITRD=No`. SHA-256 checks before and after the package and sensor work matched for both files under `/boot`. The task performed no writes to the boot or dtbo partitions.

| Final check | Result |
| --- | --- |
| `free -h` | 2.6 GiB RAM total, 538 MiB used, 715 MiB free, 2.1 GiB available. 2.0 GiB swap total, 1.1 MiB used. |
| `df -h /` | `/dev/mmcblk0p80`, 22 GiB total, 3.9 GiB used, 18 GiB available, 19% used. |
| `systemctl --failed` | Zero failed units. |

Run the [Phase 5B installer](scripts/install-phase5b-apps-and-als.sh) as root on the tablet with the adjacent overlay tree. Build logs and the eight-second monitor transcript are retained on the tablet under `/var/tmp/gta4l-phase5b-src`. The retained directory was recorded locally for manual cleanup.
