# SM-T500 performance and health verification

## Boot diagnosis

The unchanged boot took **12.163 s in the kernel and 2 min 20.211 s in userspace**, reaching `graphical.target` at 17.949 s into userspace. No reboot was performed during this track, so a new boot time is unavailable.

| Unit | Time | Evidence |
| --- | ---: | --- |
| `gta4l-bootmac-bt@hci0.service` | 1 min 4.204 s | Started at boot clock 23.628 s and logged “Bluetooth address fallback unavailable” at 87.826 s |
| `bluetooth.service` | 1 min 4.514 s | Started immediately afterward. Its pre-start command retried the same fallback until 152.152 s |
| `docker.service` | 2.523 s | On the critical chain to `graphical.target` |
| `NetworkManager.service` | 1.792 s | On the Docker critical chain |
| `NetworkManager-wait-online.service` | 0.531 s | Starts at 25.920 s and completes at 26.451 s. Docker wants `network-online.target` |

The two Bluetooth waits account for approximately 128.7 s of the total. The template and BlueZ drop-in both call `/usr/local/libexec/gta4l-bootmac bluetooth`. Previously, each call ran up to four address attempts.

The replacement helper now shares one result per kernel controller instance across both call sites and bounds the address fallback to two attempts. With an unresponsive controller, the failure path spends at most about 29 s in command timeouts and sleeps, plus scheduling overhead. The existing controller address is preserved when present and the fallback still derives `02:xx:xx:xx:xx:xx` on this tablet. A successful configuration still calls `btmgmt power on`. A mocked management test verified the existing-address, successful-fallback and exhausted-retry paths, including the duplicate invocation. The helper was deployed without restarting the Bluetooth daemon. The running boot still returned status 0x11 (Invalid Index) for HCI0 before deployment. Actual HCI0 configuration and startup duration with the new helper remain to be measured at the next authorized reboot.

## Live memory and networking

| Setting | Before | After |
| --- | --- | --- |
| `vm.swappiness` | 100 | 100 |
| `vm.page-cluster` | 0 | 0 |
| `vm.vfs_cache_pressure` | 50 | 50 |
| `vm.dirty_background_ratio` / `vm.dirty_ratio` | 5 / 15 | 5 / 15 |
| `vm.dirty_writeback_centisecs` | 500 | 1500 |
| `vm.watermark_boost_factor` | 15000 | 0 |
| `vm.watermark_scale_factor` | 10 | 125 |
| ZRAM | 2 GiB zstd, priority 100 | 2 GiB zstd, priority 100, 0 MiB swap in use |
| MGLRU mask / minimum TTL | 0x0001 / 0 ms | 0x0001 / 1000 ms |
| TCP congestion control / default qdisc | cubic / pfifo_fast | cubic / pfifo_fast |
| Maximum socket receive / send buffers | 4194304 / 4194304 bytes | 4194304 / 4194304 bytes |

`sysctl --system` exited successfully without errors. The enabled MGLRU service wrote the requested mask `7` and TTL `1000`. The mask readback stayed at `0x0001`. On arm64 the kernel reports the additional bits only when the hardware supports PTE access-flag updates and non-leaf PMD access-flag updates. The age floor protects the one-second working set and can trigger a kernel OOM earlier under severe pressure.

The 7.2.0-debian-gta4l kernel config excludes `TCP_CONG_ADVANCED` and `NET_SCH_FQ`. The `tcp_bbr` module is absent, and the kernel lists `reno cubic`. The BBR-dependent settings were skipped.

## eMMC and earlyoom

- The internal eMMC queue runs BFQ with read-ahead raised from 128 to 256 KiB and 128 requests. The udev rule passed verification, and the live queue values match it. Removable MMC and SD disks keep their default queue limits.
- Read-only spot checks used `dd if=/dev/mmcblk0p80 of=/dev/null bs=4M count=64 iflag=direct`. The 128 KiB baseline was 144 MB/s. Three 256 KiB runs measured 148, 150 and 147 MB/s. Direct I/O bypasses the kernel page cache and these samples were taken on a shared device, so the difference does not isolate the read-ahead setting or establish a throughput gain.
- `fstrim.timer` was already enabled and active. The previous persistent and runtime journal limits were 64 MiB and 32 MiB. Both journal drop-ins now set 100 MiB and 50 MiB. Journald restarted with persistent storage and compression enabled, and reported 35.7 MiB of logs against the 100 MiB persistent cap.
- Installed earlyoom 1.8.2 and verified the unit is enabled and active. The service logs confirm the requested preferences and avoidance patterns, including the 15-character process name for the touch helper. Live thresholds are 5% available memory and 10% free swap for SIGTERM, then 2.5% and 5% for SIGKILL. A live memory-exhaustion test was not run.
- SSH, Docker, NTP, Bluetooth, the sensor proxy and NetworkManager were active after deployment. Wi-Fi kept <TABLET_IP>/24.

## Battery charge control

The kernel exports `qcom-qg-battery` (PMI632 QGauge) and `tcpm-source-psy-1c40000.spmi:pmic@2:typec@1500` (the USB-C source capability supply). The class files and device tree have no `charge_control_end_threshold`, `input_suspend`, `charge_behaviour` or `constant_charge_current_max` controls. The QGauge driver allows writes only to `charge_full` and `charge_now`, which calibrate its estimate. The TCPM supply's writable properties describe the USB source, with no verified control over battery charging. The 80%/75% automation requires a writable charger control.

## Dashboard on the tablet

```text
Uptime        up 36 minutes
Load          2.53 2.55 2.22
CPU0          1805 MHz (performance)
CPU4          2016 MHz (performance)
GPU           745 MHz
SoC max temp  56.8 C
RAM           889 / 2687 MiB used
ZRAM          0 / 2048 MiB swap used
eMMC          18G free (20% used)
Wi-Fi         wlan0 <TABLET_IP>/24 (-73 dBm)
Docker        0 running
NTP           synchronized
Display       off
Battery       66% (Not charging)
earlyoom      active
gta4l-perf    active, MGLRU active (0x0001, TTL 1000 ms), bfq, TCP cubic, swappiness 100
```

The live script is executable and passed `sh -n`. It uses `iw` for native RSSI in dBm and falls back to the kernel wireless quality file or the NetworkManager signal percentage when necessary. New rootfs builds include `iw` and `earlyoom`, install the dashboard executable, and enable `gta4l-mglru.service` and `earlyoom.service` through the board preset. The build script passed `bash -n`. A full rootfs image was not built during this track.
