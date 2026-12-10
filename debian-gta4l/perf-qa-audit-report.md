# SM-T500 post-reboot performance audit

**FAIL to certify zero regressions.** The ADSP light sensor streamed live samples after reboot and all reported `0.0 lux`. QA could verify sample delivery and the D-Bus reading, but could not reproduce the response to ambient light recorded in Phase 5B. The remaining functional checks passed. Bluetooth powered on with the expected address and logged a fallback warning during registration.

Device `sm-t500` (`SM-T500/gta4lwifi`), Debian 13 arm64, Linux `7.2.0-debian-gta4l`. The single authorized `sudo systemctl reboot` was accepted at 20:33:15 KST on December 6, 2026. The boot ID changed from `9aaaf64c-a97e-4b13-8939-df4f25c0c204` to `01b97261-9480-4d20-b6f4-a2a6dd1863fc`. A Windows-side probe authenticated over SSH with the new boot ID after 72.9 seconds. Systemd measured 31.679 seconds for kernel and userspace startup, down 120.696 seconds from 152.375 seconds.

## Pre-reboot and persistence checks

| Check | Result | Evidence |
| --- | --- | --- |
| Track reports and open items | PASS | Read [Track A](perf-track-a-report.md), [Track B](perf-track-b-report.md), and [Track C](perf-track-c-report.md). Rootfs executable installation and the missing Track A preset were fixed. The live upstream downloader was installed. Bluetooth was exercised across the reboot. |
| Repo ↔ tablet LF, contents and modes | PASS | Checked all 24 deployed path mappings before and after reboot. Every post-reboot pair had identical SHA-256 digests and zero CRLF pairs. All executable mappings were mode 0755 and config mappings were 0644. The image builder and three track reports are local-only and also had zero CRLF pairs. The live `/etc/default/gta4l-perf` selects `balanced`, the same as the built-in default. |
| Shell and Python syntax | PASS | `sh -n` passed for all six shell helpers in `/usr/local/bin`, `gta4l-bootmac`, and the two defaults files. WSL `bash -n` passed for the image builder. Python successfully compiled `gta4l-touch-gestures` in memory. |
| Config and unit syntax | PASS | `node --check` passed for Firefox preferences. The JSON touch config, labwc menu and settings XML, greetd TOML, journald and systemd INI, sysctl and labwc key/value files, and preset grammar parsed. `udevadm verify` reported 2 successful rules and 0 failures. `systemd-analyze --man=no verify` passed for the performance, MGLRU and both Bluetooth units. Playback with the real mpv config parsed and ran. |
| Fresh rootfs executable wiring | PASS | Tested the builder's overlay-copy block on WSL's Linux filesystem. `stat` returned 0755 for `gta4l-perf`, `gta4l-play`, `gta4l-screen`, `gta4l-ime`, `gta4l-osk`, `gta4l-touch-gestures`, `gta4l-status`, and labwc autostart. The staged mpv config was 0644. The copy runs before `useradd`, so the existing skeleton is applied to the new account. The builder generates `ko_KR.UTF-8` for the seeded desktop environment. |
| Fresh rootfs preset wiring | PASS | `systemctl --root=… preset --preset-mode=enable-only` and `is-enabled` returned `enabled` for `gta4l-perf.service`, `gta4l-mglru.service` and an earlyoom fixture in the staged root. The builder verifies all three when bootstrapping from scratch. This tested the overlay and presets. End-to-end image building and flashing remain unverified. Desktop package and device provisioning still use the existing Phase 5 installers. |
| Official YouTube downloader | PASS | Verified upstream zipapp SHA-256 `72dc239eb5d7706361f166198753981d5353ef2d44672d0a5034a57ce595b26d`. `/usr/local/bin/yt-dlp` reported `2026.12.06` and mode 0755 after reboot. `/usr/bin/yt-dlp` still reported `2025.04.30`. Deno 2.9.8 was installed from its verified upstream arm64 archive for EJS. [yt-dlp release](https://github.com/yt-dlp/yt-dlp/releases/tag/2026.12.06) · [Deno release](https://github.com/denoland/deno/releases/tag/v2.9.8) · [EJS runtime documentation](https://github.com/yt-dlp/yt-dlp/wiki/EJS) |
| YouTube simulation with requested selector | PASS | Exit 0. Selected `136+258`, `avc1.4D401F` video and `mp4a.40.2` audio, 1280×720 at 30 fps. The extractor printed an unknown IAMF/Opus codec warning for an advertised format outside the selected pair. |
| No-delete and Git hygiene | PASS | `git status --short --untracked-files=all` showed no `D` statuses. Both staged and unstaged `git diff --name-only --diff-filter=D` were empty. No files or directories were manually deleted. Temporary staging paths were tracked locally for manual cleanup. |

## Post-reboot functional checks

| Check | Result | Evidence |
| --- | --- | --- |
| Boot completion and Bluetooth stall | PASS | `12.091s (kernel) + 19.587s (userspace) = 31.679s`. Graphical target reached at 18.408 seconds in userspace. Bluetooth bootmac ran for 5.494 seconds, then BlueZ started in 0.477 seconds by monotonic journal timestamps. Before QA those stages took about 128.7 seconds combined. |
| Failed units | PASS | `systemctl --failed --no-pager` printed `0 loaded units listed`. Repeated after display and media tests. |
| Bluetooth controller and saved rfkill | PASS | `bluetoothctl show` returned `Controller 02:xx:xx:xx:xx:xx (public)`, `Powered: yes`, `PowerState: on`. `hciconfig -a` showed `hci0`, the same address, `UP RUNNING PSCAN`, and zero RX and TX errors. `rfkill list` showed soft and hard block both `no`. The boot helper still logged `Bluetooth address fallback unavailable` before BlueZ started. The configured address and powered state were confirmed without manual Bluetooth intervention after reboot. |
| Track A performance service | PASS | `gta4l-perf.service` was active and enabled. Its boot journal logged `Applied balanced profile`. Status reported the current and boot profile as `balanced`. |
| Track A CPU, GPU, temperature | PASS | Both CPU policies used `schedutil`, with minimum 300,000 kHz, maxima 1,804,800 and 2,016,000 kHz, and two 500 µs tunables. GPU `simple_ondemand` reported 465–950 MHz, 465 MHz sampled, and 20 ms polling. An idle follow-up measured 44.6°C max SoC. Initial diagnostic samples ranged from 49.6°C to 53.1°C. |
| Track A IRQ routing | PASS | Independently resolved 16 selected GICv3 IRQs and checked every `effective_affinity_list`. Each was exactly CPU 1, 2 or 3. Display and touch GPIO chained IRQs lack an effective list as expected. |
| Labwc environment and locale | PASS | Actual running labwc environment contained `MESA_SHADER_CACHE_MAX_SIZE=512M`, `VK_DRIVER_FILES=/usr/share/vulkan/icd.d/freedreno_icd.json` and `LANG=ko_KR.UTF-8`. The same settings appeared in Waybar's inherited environment. Live libc environment was read without stopping labwc, because `/proc/<pid>/environ` only lists its exec-time environment. |
| Adreno GPU and Vulkan | PASS | `vulkaninfo --summary` with the session's ICD reported just `Turnip Adreno (TM) 610`, API 1.0.305 and Mesa 25.0.7. Wayland `eglinfo -B -p wayland` reported `FD610` for OpenGL core, compatibility, and OpenGL ES. |
| Venus decoder device and kernel logs | PASS | `/dev/video0` was present. `v4l2-ctl` listed H.264 and HEVC on VIDEO OUTPUT. The current boot had zero Venus error-level kernel records, including after media playback. Firmware 6.0.49 still leaves the encoder off. |
| mpv config, wrapper and downloader path | PASS | Plain `mpv` found yt-dlp in PATH with `/usr/local/bin` ahead of `/usr/bin`. `gta4l-play` prefers its explicit executable override or a user copy if present and resolves to the system-local copy on this tablet. Both played the test URL, logged `Using hardware decoding (v4l2m2m-copy)`, `AO: [pipewire]`, `VO: [gpu] 1280x720 nv12` and exited 0. |
| Firefox ESR platform preferences | PASS | The live `/etc/firefox-esr/90-gta4l.js` matched the repository, including the WebRender, APZ, H.264 preference strategy and cache settings. This cold-boot check validated the config. Track B tested the Firefox UI and WebRender. |
| Track C sysctls and swap | PASS | `vm.swappiness=100`, `vm.page-cluster=0`, `vm.vfs_cache_pressure=50`, `vm.dirty_background_ratio=5`, `vm.dirty_ratio=15`, `vm.dirty_writeback_centisecs=1500`, `vm.watermark_boost_factor=0`, `vm.watermark_scale_factor=125`. `swapon --show` reported 2 GiB ZRAM, priority 100, 0 B used. |
| Track C earlyoom and MGLRU | PASS | Both services were active and enabled. Earlyoom 1.8.2 loaded the Firefox preference, core-process exclusions and SIGTERM thresholds of 5% memory and 10% swap. Its startup snapshot preceded ZRAM activation. The current swap total was verified separately. MGLRU read back `0x0001` and `min_ttl_ms=1000`, consistent with Track C's hardware capability check. |
| Track C journald, fstrim and eMMC | PASS | Effective caps were `SystemMaxUse=100M` and `RuntimeMaxUse=50M`. The journal reported those limits at runtime. `fstrim.timer` was active and enabled. The eMMC queue read `none mq-deadline kyber [bfq]`, `read_ahead_kb=256`, `nr_requests=128`. |
| Track C status dashboard | PASS | `gta4l-status` exited 0 and reported CPU/GPU/thermal, RAM/ZRAM, disk, Wi-Fi, Docker, NTP, display, battery, earlyoom and MGLRU status. |
| VT7 autologin and desktop processes | PASS | `loginctl list-sessions` listed session `1`, user `debian`, `seat0`, class `user`, `tty7`. Found `labwc` (956), `waybar` (1019), `wvkbd-gta4l` (1028), `fcitx5` (1023), `gta4l-touch-gestures` (1017), `swayidle` (1018) and `dockerd` (662). |
| Touchscreen and virtual pointer | PASS | `libinput list-devices` showed Himax HX83102E Touchscreen at `/dev/input/event3` with `Calibration: -1.00 0.00 1.00 0.00 -1.00 1.00`, plus SM-T500 Virtual Pointer at `/dev/input/event5` with pointer capability. |
| Display cycle and firmware reload | PASS | `gta4l-screen off` and `on` returned 0, with a one-second gap. `wlopm` showed `DSI-1 on → off → on`. `wlr-randr` reported enabled, 1200×2000 at 60 Hz, `Transform: 90`, `Scale: 1.500000`. The kernel logged a new Himax firmware download in 207 ms at boot time +81.964 seconds. |
| NTP, SSH and Docker | PASS | `timedatectl status` reported `System clock synchronized: yes`, NTP active and `Asia/Seoul`. Wi-Fi retained `<TABLET_IP>/24` and SSH authenticated. `docker ps` returned exit 0 with an empty running-container list. |
| ADSP ambient light | **FAIL** | The ADSP remote processor was running and both FastRPC units and the proxy were active. `HasAmbientLight` returned `true`. While root held the claim with `monitor-sensor --light`, repeated `gdbus … Properties.Get … LightLevel` calls returned `(<0.0>,)` with unit `lux`. A proxy-only restart emitted a zero-valued event. A direct 12-second `ssccli --sensor light --timeout 12` run received repeated live SSC indications at `0.000000 Lux` and exited 0. A brief full-brightness white-screen test left the reading at zero and offers no controlled illumination at the sensor. A response to independent light remains unverified. [Phase 5B readings](phase5b-report.md#adsp-ambient-light-and-audio) |
| Kernel errors compared with baseline | PASS | `dmesg -l err,crit,alert,emerg` and the full persistent kernel journal identified eight messages, all present on the prior boot. They covered the SPI pin bias, missing `a630_sqe.fw`, missing codec-button and VA macro properties, three SoundWire port mismatches, and the missing MultiMedia1 backend. Two prior-boot DPU scanout/vblank messages were absent from the examined post-boot sample. |

## Selected command output

```text
$ systemd-analyze time
Startup finished in 12.091s (kernel) + 19.587s (userspace) = 31.679s
graphical.target reached after 18.408s in userspace.

$ systemd-analyze blame | head -n 15
10.065s dev-mmcblk0p80.device
 5.494s gta4l-bootmac-bt@hci0.service
 4.257s user@1000.service
 3.873s systemd-udev-trigger.service
 3.041s blueman-mechanism.service
 2.561s docker.service
 2.458s NetworkManager.service
 2.439s udisks2.service
 1.234s containerd.service
 1.201s iio-sensor-proxy.service
 1.182s zramswap.service
 1.003s wpa_supplicant.service
  757ms systemd-journald.service
  713ms systemd-remount-fs.service
  707ms polkit.service

$ systemctl --failed --no-pager
  UNIT LOAD ACTIVE SUB DESCRIPTION

0 loaded units listed.
```

```text
Selected GICv3 IRQs and effective CPU
115: 4a80000.spi CPU 3
122: gpu-irq CPU 2
123: mmc0 CPU 3
138: venus CPU 2
147: WLAN_CE_0 CPU 1
149: WLAN_CE_1 CPU 1
150: WLAN_CE_2 CPU 2
152: WLAN_CE_3 CPU 3
154: WLAN_CE_4 CPU 1
155: WLAN_CE_5 CPU 2
156: WLAN_CE_6 CPU 3
157: WLAN_CE_7 CPU 1
158: WLAN_CE_8 CPU 2
160: WLAN_CE_9 CPU 3
161: WLAN_CE_10 CPU 1
163: WLAN_CE_11 CPU 2
```

```text
$ bluetoothctl show
Controller 02:xx:xx:xx:xx:xx (public)
    Powered: yes
    PowerState: on

$ hciconfig -a
hci0: Type: Primary  Bus: UART
    BD Address: 02:xx:xx:xx:xx:xx  ACL MTU: 1024:7  SCO MTU: 60:8
    UP RUNNING PSCAN

$ wlopm
DSI-1 on
$ wlr-randr
  Enabled: yes
  Transform: 90
  Scale: 1.500000
[   81.964276] himax-hx83102e-spi spi0.0: firmware downloaded in 207 ms

[info] aqz-KE-bpKQ: Downloading 1 format(s): 136+258
format=136+258 video=avc1.4D401F audio=mp4a.40.2 res=1280x720 fps=30
Using hardware decoding (v4l2m2m-copy).
AO: [pipewire] 48000Hz 5.1 6ch floatp
VO: [gpu] 1280x720 nv12
mpv_exit=0
gta4l-play_exit=0

$ gdbus call --system --dest net.hadess.SensorProxy --object-path /net/hadess/SensorProxy --method org.freedesktop.DBus.Properties.Get net.hadess.SensorProxy LightLevel
(<0.0>,)
$ ssccli --debug --sensor light --timeout 12
Light sensor measurement: 0.000000 Lux
Light sensor measurement: 0.000000 Lux
ssccli_rc=0
```

## Integration corrections and residual findings

- Enabled the performance unit in the board preset. Updated the fresh rootfs path to apply the desktop and common overlays before `useradd`, assign 0755 to the helpers and labwc autostart, generate the locale, and validate the performance, MGLRU and earlyoom presets.
- Reproduced a BlueZ 5.82 integration fault before reboot. `btmgmt --index 0 info </dev/null` timed out with exit 124. With an empty pipe as stdin, the same command returned controller info with exit 0. The management socket accepted the public address. Updated `gta4l-bootmac` to supply pollable stdin and check address readback during asynchronous HCI registration, retaining its per-controller deduplication and bounded retries. Also used the tablet's targeted `rfkill unblock 0` to clear its saved software block, and confirmed systemd saved state `0` before reboot. The post-reboot warning remains misleading because the device registered with the expected address and powered on shortly afterward. [BlueZ 5.82 shell code](https://github.com/bluez/bluez/blob/5.82/src/shared/shell.c)
- Installed the official yt-dlp zipapp and Deno on the tablet. Both are live-device dependencies outside the repository changes. The tested URL selected H.264 and finished playback through Venus by both entry points.
- The light stream reached the raw SSC client and the D-Bus proxy exposed the same value. A test with independently varied light reaching the sensor is needed to distinguish a dark or obstructed sensor from a zero-valued sensing fault. The tablet stayed reachable and the proxy was left active.
- Existing limitations from the three track reports remain relevant. Track A measured an 18.3–23.4% decrease in its balanced single-core duty-cycle benchmark. Track B documented the 60 fps compositing limitation and the FFmpeg HEVC drain issue. Track C documented missing battery charge-control sysfs and unavailable BBR. This run verified persistence and the listed feature checks without rerunning those benchmarks or expanding platform scope.

## Repo-to-tablet SHA-256 after reboot

Each digest below matched its source under `debian-gta4l/overlay` or `debian-gta4l/overlay-labwc`. The two home configuration copies also matched their corresponding skeleton files.

| Live path | Mode | SHA-256 |
| --- | --- | --- |
| `/etc/default/earlyoom` | `0644` | `081bae65709cdc25e05d354c33fc09feb47598058beff3805245f2b4e9493f59` |
| `/etc/sysctl.d/90-gta4l-perf.conf` | `0644` | `e51236daf35353d001844c9908b39f0b6ef718d827234c4b5c80e427e875fd64` |
| `/etc/systemd/journald.conf.d/90-gta4l.conf` | `0644` | `89ec2c715c6d75b48f32e5add1e5c4dc74b68a01e314948a1358d7d334afddc3` |
| `/etc/systemd/journald.conf.d/90-gta4l-emmc.conf` | `0644` | `e97eb62c174ab06b480497d87ba9f287b7ab868e2a6a704f04cf6cbf9aee898a` |
| `/etc/systemd/system-preset/80-gta4l.preset` | `0644` | `2d2ce3a08b9fc9763521871daad7686171e54ae73f19ec77811a05eedfa833a5` |
| `/etc/systemd/system/gta4l-perf.service` | `0644` | `18779a3b040aebf4470e843c6aa3d83b76a95f337a95e0cc9e025df520f40e85` |
| `/etc/systemd/system/gta4l-mglru.service` | `0644` | `9c496759c4f9f713eb204d19a7142502baecdb30e8bc6f2c15698dd2badb1ed2` |
| `/etc/udev/rules.d/60-gta4l-iosched.rules` | `0644` | `ac4e023f29a05850273b9ede8d541b1283554876c675afb90b9a0f84fbe87471` |
| `/usr/local/bin/gta4l-perf` | `0755` | `e97baf91560dce1e344fe24f2f0840a037f72819faf95b8bae9b94436c5f6253` |
| `/usr/local/bin/gta4l-status` | `0755` | `2293b4df352f883cf5250215ec19ae7607f2ec453e3e141a1f1c3c9266b00b44` |
| `/usr/local/libexec/gta4l-bootmac` | `0755` | `d1b8be3a854834bdd9a6149b58b5dd75bd5590f72d4cb40c059d25bb72581926` |
| `/etc/firefox-esr/90-gta4l.js` | `0644` | `a15f7975b6a47e5743d976199e7a9dceadda16dfa4ff330e4aee78d0f940ab90` |
| `/etc/skel/.config/labwc/environment` | `0644` | `13b8568f03df28e6c8d38a1972ac0bf2f2b296226d2c2bbbac29cc09b65db210` |
| `/home/debian/.config/labwc/environment` | `0644` | `13b8568f03df28e6c8d38a1972ac0bf2f2b296226d2c2bbbac29cc09b65db210` |
| `/etc/skel/.config/mpv/mpv.conf` | `0644` | `f72b8fd9869d711b499505c992422ef86f1f39b9ee56d18fd21657b6fe49acc9` |
| `/home/debian/.config/mpv/mpv.conf` | `0644` | `f72b8fd9869d711b499505c992422ef86f1f39b9ee56d18fd21657b6fe49acc9` |
| `/usr/local/bin/gta4l-play` | `0755` | `dcda4338757457cb99828b822cd861a8ed30f7ee92da74c998a766a299e46699` |
| `/usr/local/bin/gta4l-screen` | `0755` | `4bace0d49961ef438e2ee978ef0bda81c53c0eb3609e807235c47d99c765f57d` |
| `/usr/local/bin/gta4l-ime` | `0755` | `068ee3bd3720d689545db9a323328f3db19a926af9f34f62c08d1b5ada1a7389` |
| `/usr/local/bin/gta4l-osk` | `0755` | `11317977573a11c44565f6bb90a566c8ebf587f60ef7920d94918a64e68f8d92` |
| `/usr/local/bin/gta4l-touch-gestures` | `0755` | `3206149147c576e0e2b7032fefc2b56117e2b0c5ec15ace43b6b0805cba78cfc` |
| `/etc/systemd/system/gta4l-bootmac-bt@.service` | `0644` | `0f13e140f6ba18380a52c592c7516a590ddb5a5316881205f0da5a81b9a28dde` |
| `/etc/systemd/system/bluetooth.service.d/90-gta4l-bootmac.conf` | `0644` | `e619eac8b27c13c0acc90f2783e5af4fafc8e4aa7a56b5b9cb6b3ac0cbeb50f9` |
| `/etc/udev/rules.d/91-gta4l-bootmac.rules` | `0644` | `49e896e10ab8daccce5ab44258850b4bd3fe228166192f5ee6aeb81aa2a12146` |

## Files for the coordinator's commit

All paths below are relative to the repository. The executable mode column indicates the requested Git mode when staging the executable helpers. The Windows worktree has `core.fileMode=false`. The QA edits affect the builder, board preset, Bluetooth helper, audit report and cleanup list.

| Path | State | Git mode |
| --- | --- | --- |
| `debian-gta4l/overlay-labwc/etc/firefox-esr/90-gta4l.js` | Modified | 100644 |
| `debian-gta4l/overlay-labwc/etc/skel/.config/labwc/environment` | Modified | 100644 |
| `debian-gta4l/overlay-labwc/etc/skel/.config/mpv/mpv.conf` | New | 100644 |
| `debian-gta4l/overlay-labwc/usr/local/bin/gta4l-play` | New | **100755** |
| `debian-gta4l/overlay/etc/default/earlyoom` | New | 100644 |
| `debian-gta4l/overlay/etc/sysctl.d/90-gta4l-perf.conf` | New | 100644 |
| `debian-gta4l/overlay/etc/systemd/journald.conf.d/90-gta4l-emmc.conf` | New | 100644 |
| `debian-gta4l/overlay/etc/systemd/journald.conf.d/90-gta4l.conf` | Modified | 100644 |
| `debian-gta4l/overlay/etc/systemd/system-preset/80-gta4l.preset` | Modified | 100644 |
| `debian-gta4l/overlay/etc/systemd/system/gta4l-mglru.service` | New | 100644 |
| `debian-gta4l/overlay/etc/systemd/system/gta4l-perf.service` | New | 100644 |
| `debian-gta4l/overlay/etc/udev/rules.d/60-gta4l-iosched.rules` | Modified | 100644 |
| `debian-gta4l/overlay/usr/local/bin/gta4l-perf` | New | **100755** |
| `debian-gta4l/overlay/usr/local/bin/gta4l-status` | New | **100755** |
| `debian-gta4l/overlay/usr/local/libexec/gta4l-bootmac` | Modified | **100755** |
| `debian-gta4l/scripts/build-rootfs-and-images.sh` | Modified | 100644, run via Bash |
| `debian-gta4l/perf-track-a-report.md` | New | 100644 |
| `debian-gta4l/perf-track-b-report.md` | New | 100644 |
| `debian-gta4l/perf-track-c-report.md` | New | 100644 |
| `debian-gta4l/perf-qa-audit-report.md` | New | 100644 |
| local cleanup manifest (ignored) | Modified | 100644 |

For direct Git checkouts, the four existing `gta4l-screen`, `gta4l-ime`, `gta4l-osk`, and `gta4l-touch-gestures` helpers under `debian-gta4l/overlay-labwc/usr/local/bin/` are also executable candidates for 100755. Their contents are outside the change set. Both the staged root and the tablet already had all four at 0755.
