# Debian 13 Trixie arm64 for the SM-T500

The audit used the Trixie 13.8 arm64 indexes for `main contrib non-free-firmware`, including architecture-independent packages, in WSL2 Ubuntu. Debian archive keyring 2025.1 verified the [InRelease](https://deb.debian.org/debian/dists/trixie/InRelease) dated 21 November 2026 09:15 UTC. All three `Packages.xz` sizes and SHA-256 digests matched that signed file. Listed versions are audit evidence. Install the versions current in the configured Trixie repositories.

## Phase 3 Core/CLI packages

| Package | Version or finding | Architecture | Component |
| --- | --- | --- | --- |
| `rmtfs` | `1.1-4` | `arm64` | `main` |
| `tqftpserv` | `1.1-4` | `arm64` | `main` |
| `qrtr-tools` | `1.1-2+b1` | `arm64` | `main` |
| `pd-mapper` | Unavailable. Use the SM6115 kernel mapper. | — | — |
| `firmware-qcom-soc` | `20250410-2` | `all` | `non-free-firmware` |
| `firmware-atheros` | `20250410-2` | `all` | `non-free-firmware` |
| `bootmac` | Unavailable. Use the overlay helper. | — | — |
| `systemd` | `257.13-1~deb13u1` | `arm64` | `main` |
| `systemd-sysv` | `257.13-1~deb13u1` | `arm64` | `main` |
| `systemd-networkd` | No separate package. The unit is in `systemd`. | — | — |
| `udev` | `257.13-1~deb13u1` | `arm64` | `main` |
| `dbus` | `1.16.2-2` | `arm64` | `main` |
| `network-manager` | `1.52.1-1` | `arm64` | `main` |
| `wpasupplicant` | `2:2.10-24` | `arm64` | `main` |
| `bluez` | `5.82-1.1` | `arm64` | `main` |
| `openssh-server` | `1:10.0p1-7+deb13u4` | `arm64` | `main` |
| `sudo` | `1.9.16p2-3+deb13u5` | `arm64` | `main` |
| `mtools` | `4.0.48-1` | `arm64` | `main` |
| `kmod` | `34.2-2` | `arm64` | `main` |
| `initramfs-tools` | `0.148.4` | `all` | `main` |
| `zram-tools` | `0.3.7-1` | `all` | `main` |
| `e2fsprogs` | `1.47.2-3+b12` | `arm64` | `main` |
| `parted` | `3.6-5+deb13u1` | `arm64` | `main` |
| `dnsmasq-base` | `2.91-1+deb13u2` | `arm64` | `main` |
| `evtest` | `1:1.35-1+b1` | `arm64` | `main` |
| `v4l-utils` | `1.30.1-1` | `arm64` | `main` |
| `alsa-utils` | `1.2.14-1` | `arm64` | `main` |
| `alsa-ucm-conf` | `1.2.14-1` | `all` | `main` |
| `usbutils` | `1:018-2` | `arm64` | `main` |
| `pciutils` | `1:3.13.0-2` | `arm64` | `main` |
| `i2c-tools` | `4.4-2` | `arm64` | `main` |
| `util-linux` | `2.41.5-0+deb13u1` | `arm64` | `main` |
| `iproute2` | `6.15.0-1` | `arm64` | `main` |
| `python3` | `3.13.5-1` | `arm64` | `main` |

- `rmtfs` and `tqftpserv` ship `rmtfs.service` and `tqftpserv.service`. Trixie's `tqftpserv` resolves `/readonly/firmware/image/` requests beside the remoteproc image in `/lib/firmware`, so the importer fills gaps in that tree. Check the requested prefix and `wlanmdsp.mbn` transfer in Phase 4 if WCN3990 fails to start. `qrtr-tools` supplies `qrtr-lookup` and the optional legacy `qrtr-ns.service`. Leave that userspace nameserver off with the kernel QRTR nameserver. [Trixie tqftpserv source](https://sources.debian.org/src/tqftpserv/1.1-4/translate.c/)
- SM6115 uses the in-kernel protection-domain mapper. The reference configuration has `CONFIG_QCOM_PD_MAPPER=m`, and the remoteproc drivers load `qcom_pd_mapper` as needed. Include the module in the installed module tree. [Kernel PD mapper and SM6115 support](https://cateee.net/lkddb/web-lkddb/QCOM_PD_MAPPER.html)
- Enable `non-free-firmware` for both firmware packages. The board-specific images, board files, FS18xx tuning and Himax firmware still come from Phase 0A's staging output. Include firmware in the initramfs when a driver probes there. `initramfs-tools-core` 0.148.4 supports `root=PARTLABEL=userdata` in `resolve_device()`. [Qualcomm package contents](https://packages.debian.org/trixie/all/firmware-qcom-soc/filelist) · [Atheros package contents](https://packages.debian.org/trixie/all/firmware-atheros/filelist)
- The rescue Ethernet service pulls in `systemd-networkd.service` from `systemd`. The single-client DHCP pool leases `172.16.42.2` on `usb0` with tablet address `172.16.42.1/24`. NetworkManager handles regular connections. `dnsmasq-base` is optional. [Trixie systemd.network documentation](https://manpages.debian.org/trixie/systemd/systemd.network.5.en.html)
- RNDIS with Microsoft OS descriptors is the default. CDC NCM is selectable in `/etc/default/gta4l-usb-gadget` before reboot and has an inbox driver on Windows 11. Automatic RNDIS binding varies with the host's driver policy. Confirm Windows/Linux enumeration, DHCP and SSH on the tablet in Phase 4. [Microsoft USB class drivers](https://learn.microsoft.com/windows-hardware/drivers/usbcon/supported-usb-classes)

## Phase 5 Labwc GUI packages

| Package | Version or finding | Architecture | Component |
| --- | --- | --- | --- |
| `pipewire` | `1.4.2-1` | `arm64` | `main` |
| `pipewire-pulse` | `1.4.2-1` | `arm64` | `main` |
| `pipewire-alsa` | `1.4.2-1` | `arm64` | `main` |
| `wireplumber` | `0.5.8-2` | `arm64` | `main` |
| `libspa-0.2-bluetooth` | `1.4.2-1` | `arm64` | `main` |
| `mesa-vulkan-drivers` | `25.0.7-2+deb13u1` | `arm64` | `main` |
| `libgl1-mesa-dri` | `25.0.7-2+deb13u1` | `arm64` | `main` |
| `libegl-mesa0` | `25.0.7-2+deb13u1` | `arm64` | `main` |
| `libgles2-mesa` | Unavailable. Install `libgles2` with `libegl-mesa0` and `libgl1-mesa-dri`. | — | — |
| `libgles2` | `1.7.0-1+b2` | `arm64` | `main` |
| `mesa-utils` | `9.0.0-2+b2` | `arm64` | `main` |
| `vulkan-tools` | `1.4.304.0+dfsg1-1` | `arm64` | `main` |
| `gstreamer1.0-plugins-good` | `1.26.2-1+deb13u2` | `arm64` | `main` |
| `gstreamer1.0-plugins-bad` | `1.26.2-3+deb13u3` | `arm64` | `main` |
| `mpv` | `0.40.0-3+deb13u1` | `arm64` | `main` |
| `labwc` | `0.8.3-1` | `arm64` | `main` |
| `waybar` | `0.12.0-1` | `arm64` | `main` |
| `foot` | `1.21.0-2` | `arm64` | `main` |
| `wvkbd` | `0.15-1` | `arm64` | `main` |
| `squeekboard` | `1.43.1-1` | `arm64` | `main` |
| `fuzzel` | `1.12.0+ds-1` | `arm64` | `main` |
| `swaybg` | `1.2.1-1+b1` | `arm64` | `main` |
| `swayidle` | `1.8.0-1+b1` | `arm64` | `main` |
| `swaylock` | `1.8.2-1` | `arm64` | `main` |
| `wl-clipboard` | `2.2.1-2` | `arm64` | `main` |
| `grim` | `1.4.0+ds-2+b2` | `arm64` | `main` |
| `slurp` | `1.5.0-1+b1` | `arm64` | `main` |
| `brightnessctl` | `0.5.1-3.1+b1` | `arm64` | `main` |
| `greetd` | `0.10.3-4` | `arm64` | `main` |
| `tuigreet` | `0.9.1-5` | `arm64` | `main` |
| `fonts-noto-core` | `20201225-2` | `all` | `main` |
| `fonts-noto-cjk` | `1:20240730+repack1-1` | `all` | `main` |
| `libegl1` | `1.7.0-1+b2` | `arm64` | `main` |
| `mesa-libgallium` | `25.0.7-2+deb13u1` | `arm64` | `main` |
| `wlr-randr` | `0.4.1-1` | `arm64` | `main` |
| `procps` | `2:4.0.4-9` | `arm64` | `main` |

- The extracted `mesa-vulkan-drivers` package includes `libvulkan_freedreno.so` for Turnip. GLVND supplies the GLES client library through `libgles2`. Mesa supplies the EGL vendor library and Freedreno driver. Phase 5 includes runtime tests for Adreno 610 rendering and Venus video decode.
- Debian's `alsa-ucm-conf` ships `/usr/share/alsa/ucm2/conf.d`. The tablet overlay adds the `sm4250/Samsung-Galaxy-Tab-A7.conf` card entry and its `Samsung/gta4l/HiFi.conf` verb definitions. Trixie's WirePlumber 0.5.8 uses the `monitor.alsa.rules` SPA-JSON configuration fragment for S16LE. [ALSA UCM lookup](https://www.alsa-project.org/alsa-doc/alsa-lib/group__ucm__conf.html) · [WirePlumber ALSA rules](https://pipewire.pages.freedesktop.org/wireplumber/daemon/configuration/alsa.html)
- Install `wlr-randr` for 1.5× scaling of the first DSI output and `procps` for Waybar's keyboard button. `wvkbd-mobintl` starts hidden and toggles on `SIGRTMIN`. Use one on-screen keyboard. `squeekboard` is optional. [Trixie wvkbd manual](https://manpages.debian.org/trixie/wvkbd/wvkbd.1.en.html)

## Phase 5 Sensor packages

| Package | Version or finding | Architecture | Component |
| --- | --- | --- | --- |
| `iio-sensor-proxy` | `3.7-3` | `arm64` | `main` |
| `libssc` | Unavailable | — | — |
| `libssc0` | Unavailable | — | — |
| `libssc-dev` | Unavailable | — | — |
| `hexagonrpcd` | `0.3.2-2` | `arm64` | `main` |
| `libssc2` | Unavailable | — | — |

The stock `iio-sensor-proxy` 3.7-3 arm64 ELF has no libssc dependency and its service address-family allowlist omits `AF_QIPCRTR`. The tablet's ADSP sensors need an SSC-enabled proxy. Keep both the sensor overlay and the stock proxy out of the Phase 4 image. [Trixie iio-sensor-proxy source](https://sources.debian.org/src/iio-sensor-proxy/3.7-3/)

For Phase 5, rebuild the [Debian libssc source package](https://sources.debian.org/src/libssc/0.4.4-2/) in a clean Trixie arm64 build environment using Trixie's `libqmi-glib-dev` 1.36.0-1, `libprotobuf-c-dev` 1.5.1-1, GLib development headers, Meson and the package's remaining build dependencies. Then build iio-sensor-proxy 3.8 or newer with `-Dssc-support=enabled` against the locally built `libssc-dev`. Repackage it for Trixie, check the ELF links to `libssc.so.2`, and make sure its service permits `AF_QIPCRTR` before testing with `monitor-sensor`. [libssc build and service requirements](https://sources.debian.org/src/libssc/0.4.4-2/README.md)

`hexagonrpcd-gta4l` is the local patched daemon. Its patch serves `sns_reg_version` alongside the registry. The overlay uses the Phase 0A sensor files for SoC 444 and a writable copy of them in `/var/lib/gta4l-sensors`. The stock Debian daemon has a different firmware layout and service configuration. Install the local binary in `/usr/local/bin` for this overlay.

## Optional Docker/Podman packages

| Package | Version or finding | Architecture | Component |
| --- | --- | --- | --- |
| `docker.io` | `26.1.5+dfsg1-9+deb13u1+b1` | `arm64` | `main` |
| `podman` | `5.4.2+ds1-2+b2` | `arm64` | `main` |

Trixie publishes both options. Validate namespaces, cgroup v2, overlayfs and networking against the Phase 2 kernel before installing a container runtime.

## Overlay assembly

Apply `overlay/` to the Phase 3 root filesystem and copy the Phase 0A device firmware into the matching paths. Set helper files under `usr/local/sbin` and `usr/local/libexec` to mode 0755 and configuration files to 0644. Windows and WSL source permissions may be synthesized by DrvFs. On the assembled image, enable the units in `80-gta4l.preset` marked `enable`. The preset defines policy and takes effect when applied by the image builder or systemd.

- `overlay/` provides the USB gadget, udev role trigger, networkd lease and NetworkManager exclusion. It also installs the ext4 resize service, firmware import, Wi-Fi and Bluetooth address helpers, UCM and WirePlumber routing, battery count persistence, touch/jack/wakeup rules, zram, VM tuning, journal limits and environment defaults.
- `overlay-sensors/` adds opt-in FastRPC module loading, device permissions, the service account, two ADSP services and the suspend/resume helper. Install and enable during Phase 5 after staging the SoC 444 registry, config and DSP files. Confirm the registry is recognized and ADSP stays up across suspend before enabling the sensor proxy.
- `overlay-labwc/` seeds the compositor, session environment, application menu, panel scaling, Waybar status and keyboard controls, and Foot defaults. Apply it before creating the desktop user, or merge the defaults into an existing user's home.

## Boot image and cross-build verification

`scripts/build-bootimg.py` consumes a gzipped arm64 Linux Image, a Debian initramfs, Linux and U-Boot DTBs and gzipped U-Boot. It puts U-Boot in the Android v2 kernel slot and the inline Linux FIT in the ramdisk slot. It validates the FDT and padded boot partition limit of 100,663,296 bytes, writes an Android v2 image ID and can package the output as USTAR with one `boot.img` member. [Android mkbootimg reference](https://android.googlesource.com/platform/system/tools/mkbootimg/+/refs/heads/main/mkbootimg.py)

| Android v2 field | Stock backup | Generated port |
| --- | ---: | ---: |
| Page size | 4096 | 4096 |
| Header version, size | 2, 1660 | 2, 1660 |
| Kernel load address | `0x00008000` | `0x00008000` |
| Ramdisk load address | `0x02000000` | `0x20000000` |
| Tags address | `0x01e00000` | `0x01e00000` |
| DTB load address | `0x01f00000` | `0x01f00000` |

The stock byte offsets read from the Phase 0A `boot.img` were kernel `0x1000`, ramdisk `0xf10000` and DTB `0xfd8000`. The port follows `deviceinfo` for the FIT ramdisk load address and the reference builder for 4096-byte alignment. Actual file offsets after the first page depend on payload sizes. The FIT loads and enters Linux at `0x80000000`, matching the reference.

The WSL self-test used the Phase 2 U-Boot binary and DTB with fixture Linux and initramfs payloads. It produced a 663,552-byte Android image with a 67,188-byte FIT. `mkimage -l` decoded all three arm64 payloads and SHA-256 nodes, and `fdtget` confirmed the `conf-1` kernel, ramdisk and FDT links. The Android header, payload alignment, image ID and unmodified USTAR member were also checked. This command reproduces the external FIT inspection for a generated image.

```sh
python3 -c 'import struct,sys; from pathlib import Path; b=Path(sys.argv[1]).read_bytes(); k,_,r=struct.unpack_from("<3I",b,8); p=struct.unpack_from("<I",b,36)[0]; o=p+((k+p-1)//p)*p; Path(sys.argv[2]).write_bytes(b[o:o+r])' boot.img linux.itb
mkimage -l linux.itb
```

`scripts/build-hexagonrpcd.sh` built commit `da7a3742ab8d5273a281b70ee11f16fb2cb6a690` using Meson 1.5.2, Jammy arm64 GCC 11.4.0 and the Debian 6.12 FastRPC UAPI header. `libhexagonrpc` is statically linked. The published executable is an AArch64 ELF PIE of 64,896 bytes. The dynamic version requirements are `GLIBC_2.17`, `GLIBC_2.33` and `GLIBC_2.34`. QEMU ran its help command with both Jammy's arm64 loader and Trixie's glibc 2.41 loader.

```text
bfa7186fb18da7e56b080cf50836b2d424dbd8a10e43912f811b5d754b2e98a2  hexagonrpcd-gta4l
```

The overlay units passed verification with Trixie systemd 257. Firmware fixture tests covered the pre-staged no-op, binary FAT extraction, split-image aliases and the Android vendor extent parser. WSL also exercised the no-UDC path. Hardware verification remains for ABL boot, live resize, gadget enumeration, actual audio routes, Himax orientation and sensor stability.
